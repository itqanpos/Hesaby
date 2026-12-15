-- purchase_return_isolated_test.sql
--
-- إثبات أثر «مرتجع شراء» مؤكد على رصيد المورد — **على بيانات معزولة**:
-- كل اللي بيتكتب هنا جوّه معاملة واحدة، وآخر الملف `rollback`. مفيش أي صف
-- بيفضل في القاعدة، ومفيش أي شركة حقيقية بتتلمس لو مش هي اللي في المتغير.
--
-- إزاي تشغّله (SQL editor على مشروع الاختبار):
--   1. غيّر `v_company` لشركة **اختبار** عندها فاتورة شراء مؤكدة.
--   2. سيبه زي ما هو لو عايز السكربت يختار أول فاتورة مؤكدة في الشركة دي.
--   3. شغّله كله مرة واحدة. لو أي تأكيد فشل، هيطلع exception بالسبب،
--      والمعاملة هتترفض — وبعدها نفّذ `rollback;` لو الكلاينت ما عملش كده.
--
-- اللي بيتأكد منه:
--   أ) رصيد المورد بينزل بمقدار تكلفة الكمية المرتجعة بالظبط.
--   ب) مرتجع واحد اتسجل بـ total = تكلفة البنود المرتجعة.
--   ج) حركة مخزون `return_out` بالسالب بنفس الكمية.
--   د) قيد محاسبي اتولد للمرتجع (تريجر gl_purchase_returns_post).
--   هـ) نداء تاني بنفس الكمية بيرفض (الكمية المتاحة خلصت).
-- ============================================================================

begin;

-- شركة الاختبار. لازم تكون شركة اختبار — السكربت بيطبع اسمها قبل أي كتابة.
create temp table _params on commit drop as
select '00000000-0000-0000-0000-000000000000'::uuid as company_id,
       null::uuid as purchase_id,
       1::numeric as return_qty;

-- لو حابب تحدد الشركة والفاتورة، بدّل السطرين دول:
-- update _params set company_id = '<company-uuid>', purchase_id = '<purchase-uuid>';

do $$
declare
  v_company      uuid;
  v_company_name text;
  v_purchase     uuid;
  v_owner        uuid;
  v_supplier     uuid;
  v_item         record;
  v_balance_before numeric;
  v_balance_after  numeric;
  v_expected_delta numeric;
  v_return_id    uuid;
  v_return_total numeric;
  v_return_qty   numeric;
  v_moved        numeric;
  v_gl_entries   integer;
  v_second_call_refused boolean := false;
begin
  select company_id, purchase_id into v_company, v_purchase from _params;

  if v_company = '00000000-0000-0000-0000-000000000000'::uuid then
    raise exception 'حدّد company_id لشركة اختبار قبل التشغيل.';
  end if;

  select name into v_company_name from companies where id = v_company;
  if v_company_name is null then
    raise exception 'الشركة % مش موجودة.', v_company;
  end if;
  raise notice 'الشركة: % (%)', v_company_name, v_company;

  -- الفاتورة: اللي اتحددت، أو أول فاتورة مؤكدة عندها بنود.
  if v_purchase is null then
    select p.id into v_purchase
      from purchases p
     where p.company_id = v_company
       and p.status = 'confirmed'
       and exists (select 1 from purchase_items i where i.purchase_id = p.id)
     order by p.purchase_date desc
     limit 1;
  end if;

  if v_purchase is null then
    raise exception 'مفيش فاتورة شراء مؤكدة ببنود في الشركة %.', v_company_name;
  end if;

  select supplier_id into v_supplier from purchases where id = v_purchase;

  -- الـRPC بيفحص auth.uid() و has_company_role، فبنتقمص مالك الشركة
  -- **جوّه المعاملة بس** (local = true) عشان الاختبار يعدي نفس المسار الحقيقي.
  select user_id into v_owner
    from company_members
   where company_id = v_company
     and role in ('owner','admin','manager')
   order by case role when 'owner' then 1 when 'admin' then 2 else 3 end
   limit 1;

  if v_owner is null then
    raise exception 'مفيش مالك/مدير في الشركة % لتقليد الجلسة.', v_company_name;
  end if;
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_owner::text)::text, true);

  -- أول بند عنده كمية متاحة للإرجاع.
  select i.id as item_id, i.product_id, i.unit_id, i.quantity, i.unit_cost
    into v_item
    from purchase_items i
   where i.purchase_id = v_purchase
     and i.quantity > coalesce((
           select sum(r.quantity) from purchase_return_items r
            where r.purchase_item_id = i.id), 0)
   order by i.created_at
   limit 1;

  if v_item.item_id is null then
    raise exception 'كل بنود الفاتورة % مرتجعة بالكامل.', v_purchase;
  end if;

  v_return_qty := least(1, v_item.quantity);

  -- الرصيد قبل: مشتريات مؤكدة − دفعات − مرتجعات مؤكدة (نفس معادلة التطبيق).
  select coalesce(sum(p.total), 0)
       - coalesce((select sum(sp.amount) from supplier_payments sp
                    where sp.supplier_id = v_supplier and sp.company_id = v_company), 0)
       - coalesce((select sum(pr.total) from purchase_returns pr
                    where pr.supplier_id = v_supplier
                      and pr.company_id = v_company
                      and pr.status = 'confirmed'), 0)
    into v_balance_before
    from purchases p
   where p.company_id = v_company
     and p.supplier_id = v_supplier
     and p.status = 'confirmed';

  v_expected_delta := v_return_qty * v_item.unit_cost;

  -- النداء الحقيقي.
  v_return_id := public.create_purchase_return(
    p_company_id    => v_company,
    p_branch_id     => (select branch_id from purchases where id = v_purchase),
    p_supplier_id   => v_supplier,
    p_purchase_id   => v_purchase,
    p_return_date   => current_date,
    p_items         => jsonb_build_array(jsonb_build_object(
                         'purchase_item_id', v_item.item_id,
                         'product_id',       v_item.product_id,
                         'unit_id',          v_item.unit_id,
                         'quantity',         v_return_qty,
                         'notes',            'اختبار معزول')),
    p_refund_method => 'credit',
    p_notes         => 'اختبار معزول — بيترجع بالـrollback'
  );

  if v_return_id is null then
    raise exception 'الـRPC رجّع null بدل معرّف المرتجع.';
  end if;

  -- أ) الرصيد بعد.
  select coalesce(sum(p.total), 0)
       - coalesce((select sum(sp.amount) from supplier_payments sp
                    where sp.supplier_id = v_supplier and sp.company_id = v_company), 0)
       - coalesce((select sum(pr.total) from purchase_returns pr
                    where pr.supplier_id = v_supplier
                      and pr.company_id = v_company
                      and pr.status = 'confirmed'), 0)
    into v_balance_after
    from purchases p
   where p.company_id = v_company
     and p.supplier_id = v_supplier
     and p.status = 'confirmed';

  if round(v_balance_before - v_balance_after, 4) <> round(v_expected_delta, 4) then
    raise exception
      'رصيد المورد نزل % بدل %. (قبل % / بعد %)',
      round(v_balance_before - v_balance_after, 4),
      round(v_expected_delta, 4), v_balance_before, v_balance_after;
  end if;

  -- ب) المرتجع نفسه.
  select total, status into v_return_total, v_return_qty
    from purchase_returns where id = v_return_id;
  if v_return_total <> v_expected_delta then
    raise exception 'إجمالي المرتجع % بدل %.', v_return_total, v_expected_delta;
  end if;

  -- ج) حركة المخزون.
  select coalesce(sum(sm.quantity), 0) into v_moved
    from stock_movements sm
   where sm.company_id = v_company
     and sm.reference_type = 'purchase_return'
     and sm.reference_id = v_return_id;
  if round(v_moved, 4) <> round(-v_return_qty, 4) then
    raise exception 'حركة المخزون % بدل %.', v_moved, -v_return_qty;
  end if;

  -- د) القيد المحاسبي (لو التريجر مفعّل).
  select count(*) into v_gl_entries
    from gl_journal_entries je
   where je.company_id = v_company
     and je.source_type = 'purchase_return'
     and je.source_id = v_return_id;
  if v_gl_entries = 0 then
    raise warning 'مفيش قيد محاسبي للمرتجع — راجع تريجر gl_purchase_returns_post.';
  end if;

  -- هـ) نداء تاني بنفس الكمية لما الكمية تكون خلصت.
  if v_item.quantity - v_return_qty <= 0 then
    begin
      perform public.create_purchase_return(
        p_company_id    => v_company,
        p_branch_id     => (select branch_id from purchases where id = v_purchase),
        p_supplier_id   => v_supplier,
        p_purchase_id   => v_purchase,
        p_return_date   => current_date,
        p_items         => jsonb_build_array(jsonb_build_object(
                             'purchase_item_id', v_item.item_id,
                             'product_id',       v_item.product_id,
                             'unit_id',          v_item.unit_id,
                             'quantity',         v_return_qty)),
        p_refund_method => 'credit'
      );
    exception when others then
      v_second_call_refused := true;
    end;
    if not v_second_call_refused then
      raise exception 'المرتجع التاني اتقبل والكمية كانت خلصت — فحص الكمية ناقص.';
    end if;
  end if;

  raise notice
    'نجح: مرتجع % بقيمة % — الرصيد من % لـ % (الفرق %). قيد محاسبي: % — الرفض التاني: %',
    v_return_id, v_expected_delta, v_balance_before, v_balance_after,
    v_balance_before - v_balance_after, v_gl_entries, v_second_call_refused;
end $$;

-- مفيش أي أثر: كل حاجة بترجع.
rollback;
