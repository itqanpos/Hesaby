-- ============================================================================
-- Test      : balance_snapshot_writes_test.sql
-- Purpose   : يثبت إن **بيعة حقيقية** بتاخد snapshot على صفها. مش أرقام اصطناعية.
--
--             الدرس اللي الميجريشن 202612161000 وقعت فيه: بلوك التحقق اختبر دالة
--             الحساب الخالصة وبصّ على نص تعريف الدالة، فما شافش إن التريجر مش
--             بيكتب حاجة على البرودكشن. الاختبار ده بيعمل اللي محمد وطارق بيعملوه:
--             بيعة من RPC التطبيق نفسه، وبعدين بيقرا الصف من الجدول.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f balance_snapshot_writes_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * أي فحص بيفشل بيرمي exception (مش warning).
--   * بيدوّر على مندوب عنده عهدة فيها رصيد، وبيطبع اللي اختاره قبل ما يبدأ.
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_rep        record;
  v_product    record;
  v_customer   uuid;
  v_balance    numeric;
  v_sale_id    uuid;
  v_sale       record;
  v_client     uuid := gen_random_uuid();
begin
  -- (1) مندوب نشط عنده مخزن عهدة، وعنده صنف برصيد في كتالوجه
  for v_rep in
    select sr.id, sr.user_id, sr.company_id, sr.branch_id, sr.warehouse_id
      from public.sales_reps sr
     where sr.is_active = true
       and sr.warehouse_id is not null
       and sr.user_id is not null
     order by sr.created_at desc
     limit 10
  loop
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_rep.user_id::text, 'role', 'authenticated')::text, true);

    begin
      select c.product_id, c.default_unit_id, c.default_price, c.stock_qty
        into v_product
        from public.get_rep_pos_catalogue(v_rep.company_id, v_rep.branch_id) c
       where c.stock_qty >= 1
         and c.default_price > 0
       order by c.stock_qty desc
       limit 1;
    exception
      when others then
        v_product := null;
    end;

    exit when v_product.product_id is not null;
  end loop;

  if v_product.product_id is null then
    raise exception 'مفيش مندوب عنده صنف برصيد في عهدته. الاختبار محتاج واحد عشان يعمل بيعة حقيقية.';
  end if;

  -- (2) عميل في نفس الشركة
  select c.id into v_customer
    from public.customers c
   where c.company_id = v_rep.company_id
   order by c.created_at desc
   limit 1;

  if v_customer is null then
    raise exception 'مفيش عميل في الشركة %. الاختبار محتاج عميل للبيعة.', v_rep.company_id;
  end if;

  -- (3) الرصيد قبل البيعة (من المستندات، مش من عمود محفوظ)
  v_balance := public.customer_balance_expected(v_customer);

  raise notice 'الشركة: % · المندوب: % · الصنف: % · العميل: % · رصيده قبل البيعة: %',
    v_rep.company_id, v_rep.id, v_product.product_id, v_customer, v_balance;

  -- (4) بيعة حقيقية من نفس RPC اللي التطبيق بيناديها (آجل: مفيش دفعات ولا وردية)
  v_sale_id := public.create_rep_sale(
    v_rep.company_id,
    v_client,
    jsonb_build_object(
      'customer_id', v_customer,
      'discount', 0,
      'paid_amount', 0,
      'notes', 'اختبار snapshot الرصيد',
      'items', jsonb_build_array(jsonb_build_object(
        'product_id', v_product.product_id,
        'unit_id', v_product.default_unit_id,
        'quantity', 1,
        'unit_price', v_product.default_price
      ))
    )
  );

  if v_sale_id is null then
    raise exception 'create_rep_sale ما رجّعتش رقم فاتورة.';
  end if;

  -- (5) الصف من الجدول — ده اللي محمد شافه فاضي
  select id, status, total, previous_balance, total_required, paid_at_sale,
         new_balance, balance_snapshot_at
    into v_sale
    from public.sales
   where id = v_sale_id;

  raise notice 'الفاتورة %: الحالة % · الإجمالي % · رصيد سابق % · مطلوب % · مدفوع % · جديد % · snapshot %',
    v_sale.id, v_sale.status, v_sale.total, v_sale.previous_balance,
    v_sale.total_required, v_sale.paid_at_sale, v_sale.new_balance,
    v_sale.balance_snapshot_at;

  if v_sale.balance_snapshot_at is null then
    raise exception 'الفاتورة اتأكدت من غير balance_snapshot_at. ده بالظبط الباج: التريجر ما كتبش snapshot على بيعة حقيقية.';
  end if;

  if v_sale.previous_balance is distinct from v_balance then
    raise exception 'الرصيد السابق غلط. المتوقع % واللي اتكتب %.', v_balance, v_sale.previous_balance;
  end if;

  if v_sale.total_required is distinct from (v_balance + v_sale.total) then
    raise exception 'المطلوب غلط. المتوقع % واللي اتكتب %.', v_balance + v_sale.total, v_sale.total_required;
  end if;

  if v_sale.paid_at_sale is distinct from 0 then
    raise exception 'المدفوع في بيعة آجلة لازم 0، واللي اتكتب %.', v_sale.paid_at_sale;
  end if;

  if v_sale.new_balance is distinct from (v_balance + v_sale.total) then
    raise exception 'الرصيد الجديد غلط. المتوقع % واللي اتكتب %.', v_balance + v_sale.total, v_sale.new_balance;
  end if;

  raise notice 'نجح: بيعة حقيقية اتأكدت وsnapshot الرصيد اتكتب على صفها بالأرقام الصح.';
end $$;

rollback;
