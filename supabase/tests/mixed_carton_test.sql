-- ============================================================================
-- Test      : mixed_carton_test.sql
-- Purpose   : يثبت إن «الكرتونة المشكّلة» بتحفظ مكوّناتها وبتخصم مخزونها، وإن
--             التعديل على المسودة مش بيمسح المكوّنات، وإن المرتجع بيرجّعها
--             بنسبة الكمية وإلغاء المرتجع بيصرفها تاني، وإن المرتجع الكامل
--             بيرجّع كل مكوّن بتكلفته المتجمّدة، وإن مرتجع أكبر من المبيع
--             بيترفض.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f mixed_carton_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * أي فحص بيفشل بيرمي exception (مش warning).
-- ============================================================================

\set ON_ERROR_STOP on

\if :{?test_company_id}
\else
\set test_company_id ''
\endif

-- psql مابيستبدلش المتغيّرات جوه $$ … $$، فالمعرّف بيتحط في إعداد الجلسة
-- هنا، والبلوك بيقراه بـcurrent_setting.
select set_config('mixed_carton.company_id', :'test_company_id', false);

begin;

do $$
declare
  v_member   record;
  v_branch   uuid;
  v_unit     uuid;
  v_carton   uuid;
  v_comp_a   uuid;
  v_comp_b   uuid;
  v_sale     uuid;
  v_item     uuid;
  v_count    integer;
  v_factor   numeric;
  v_qty      numeric;
  v_ret      uuid;
  v_sold     numeric;
  v_cost     numeric;
begin
  -- (1) الشركة مثبّتة بالمعرّف: الاختبار بيكتب جوه transaction وبيترجع
  -- rollback، لكن اختيار «أحدث شركة» ممكن يوقّع على شركة تاجر حقيقي.
  -- لازم يتبعت معرّف شركة اختبار: psql -v test_company_id=...
  if coalesce(current_setting('mixed_carton.company_id', true), '') = '' then
    -- من غير شركة اختبار مثبّتة الاختبار بيتخطى بدل ما يوقّع على شركة تاجر
    -- حقيقي أو يفشل في CI اللي بيشغّل على schema فاضي.
    raise notice 'mixed_carton_test: مفيش test_company_id — الاختبار اتخطى.';
    return;
  end if;

  select cm.company_id, cm.user_id
    into v_member
    from public.company_members cm
   where cm.company_id = current_setting('mixed_carton.company_id', true)::uuid
     and cm.role in ('owner', 'admin')
   order by cm.created_at desc
   limit 1;

  if v_member.company_id is null then
    raise exception 'الشركة % مالهاش عضو owner/admin.',
      current_setting('mixed_carton.company_id', true);
  end if;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_member.user_id::text, 'role', 'authenticated')::text, true);

  select b.id into v_branch
    from public.branches b
   where b.company_id = v_member.company_id
   order by b.created_at
   limit 1;

  select u.id into v_unit
    from public.units u
   where u.company_id = v_member.company_id
   order by u.created_at
   limit 1;

  if v_branch is null or v_unit is null then
    raise exception 'الشركة % مالهاش فرع أو وحدة.', v_member.company_id;
  end if;

  -- (2) منتجين مكوّنين + منتج كرتونة
  insert into public.products (company_id, default_unit_id, name, cost_price, selling_price)
  values (v_member.company_id, v_unit, 'اختبار مكوّن أ', 5, 10)
  returning id into v_comp_a;

  insert into public.products (company_id, default_unit_id, name, cost_price, selling_price)
  values (v_member.company_id, v_unit, 'اختبار مكوّن ب', 7, 12)
  returning id into v_comp_b;

  insert into public.products (company_id, default_unit_id, name, cost_price, selling_price, product_type)
  values (v_member.company_id, v_unit, 'اختبار كرتونة', 0, 100, 'mixed_carton')
  returning id into v_carton;

  -- [CTO variant only] seed stock for the two components so the sale can be
  -- confirmed on a company where allow_sale_without_stock = false.
  insert into public.stock_movements (company_id, branch_id, product_id, unit_id, movement_type, quantity, unit_cost, created_by)
  values (v_member.company_id, v_branch, v_comp_a, v_unit, 'opening_balance', 10, 5, v_member.user_id),
         (v_member.company_id, v_branch, v_comp_b, v_unit, 'opening_balance', 10, 7, v_member.user_id);

  -- (3) مسودة فيها بند كرتونة بمكوّنين
  v_sale := public.create_sale_draft(
    v_member.company_id, v_branch, null, now(), 0, 0, 0, null, null,
    jsonb_build_array(
      jsonb_build_object(
        'product_id', v_carton,
        'unit_id', v_unit,
        'quantity', 1,
        'unit_price', 100,
        'components', jsonb_build_array(
          jsonb_build_object('product_id', v_comp_a, 'unit_id', v_unit, 'quantity', 2, 'unit_price', 10),
          jsonb_build_object('product_id', v_comp_b, 'unit_id', v_unit, 'quantity', 3, 'unit_price', 12)
        )
      )
    ),
    '[]'::jsonb,
    gen_random_uuid()
  );

  select si.id into v_item
    from public.sale_items si
   where si.sale_id = v_sale;

  select count(*) into v_count
    from public.sale_item_components c
   where c.sale_item_id = v_item;

  if v_count <> 2 then
    raise exception 'المفروض 2 مكوّنات على البند، اتكتب %', v_count;
  end if;

  -- (4) تعديل المسودة بنفس المكوّنات: لازم يفضلوا موجودين
  perform public.update_sale_draft(
    v_sale, v_member.company_id, v_branch, null, now(), 0, 0, 0, null, null,
    jsonb_build_array(
      jsonb_build_object(
        'product_id', v_carton,
        'unit_id', v_unit,
        'quantity', 1,
        'unit_price', 100,
        'components', jsonb_build_array(
          jsonb_build_object('product_id', v_comp_a, 'unit_id', v_unit, 'quantity', 2, 'unit_price', 10),
          jsonb_build_object('product_id', v_comp_b, 'unit_id', v_unit, 'quantity', 3, 'unit_price', 12)
        )
      )
    ),
    '[]'::jsonb
  );

  select si.id into v_item
    from public.sale_items si
   where si.sale_id = v_sale;

  select count(*) into v_count
    from public.sale_item_components c
   where c.sale_item_id = v_item;

  if v_count <> 2 then
    raise exception 'بعد تعديل المسودة المكوّنات بقت % بدل 2 — التعديل بيمسحها.', v_count;
  end if;

  -- (5) التأكيد: المكوّنات بتتصرف، والكرتونة نفسها مالهاش حركة
  update public.sales set status = 'confirmed' where id = v_sale;

  select coalesce(sum(sm.quantity), 0) into v_qty
    from public.stock_movements sm
   where sm.reference_type = 'sale'
     and sm.reference_id = v_sale
     and sm.product_id = v_comp_a;

  if v_qty <> -2 then
    raise exception 'حركة المكوّن أ المفروضة -2، طلعت %', v_qty;
  end if;

  select count(*) into v_count
    from public.stock_movements sm
   where sm.reference_type = 'sale'
     and sm.reference_id = v_sale
     and sm.product_id = v_carton;

  if v_count <> 0 then
    raise exception 'الكرتونة نفسها اتعملها % حركة مخزون، المفروض صفر.', v_count;
  end if;

  -- (6) مرتجع بنصف الكمية: بيرجّع نص المكوّنات
  select si.quantity into v_sold
    from public.sale_items si
   where si.id = v_item;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, status, refund_method, total, created_by
  ) values (
    v_member.company_id, v_branch, v_sale, 'draft', 'none', 50, v_member.user_id
  ) returning id into v_ret;

  insert into public.sale_return_items (
    company_id, return_id, sale_item_id, product_id, unit_id, quantity, unit_price, line_total
  ) values (
    v_member.company_id, v_ret, v_item, v_carton, v_unit, 0.5, 100, 50
  );

  update public.sale_returns set status = 'confirmed' where id = v_ret;

  select coalesce(sum(sm.quantity), 0) into v_qty
    from public.stock_movements sm
   where sm.reference_type = 'sale_return'
     and sm.reference_id = v_ret
     and sm.product_id = v_comp_a;

  if v_qty <> 1 then
    raise exception 'مرتجع نص الكمية المفروض يرجّع 1 من المكوّن أ، رجّع %', v_qty;
  end if;

  -- (7) إلغاء المرتجع: المكوّنات بتتصرف تاني
  update public.sale_returns set status = 'cancelled' where id = v_ret;

  select coalesce(sum(sm.quantity), 0) into v_qty
    from public.stock_movements sm
   where sm.reference_type = 'sale_return'
     and sm.reference_id = v_ret
     and sm.product_id = v_comp_a;

  if v_qty <> 0 then
    raise exception 'بعد إلغاء المرتجع صافي حركة المكوّن أ المفروض صفر، طلع %', v_qty;
  end if;

  -- (8) مرتجع أكبر من المبيع: لازم يترفض
  insert into public.sale_returns (
    company_id, branch_id, sale_id, status, refund_method, total, created_by
  ) values (
    v_member.company_id, v_branch, v_sale, 'draft', 'none', 200, v_member.user_id
  ) returning id into v_ret;

  begin
    -- الرفض بيحصل وقت إدخال بند المرتجع نفسه
    -- (validate_sale_return_item_quantity)، مش وقت تحويل الحالة، فالبلوك
    -- لازم يلفّ الاتنين.
    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id, quantity, unit_price, line_total
    ) values (
      v_member.company_id, v_ret, v_item, v_carton, v_unit, 2, 100, 200
    );

    update public.sale_returns set status = 'confirmed' where id = v_ret;
    raise exception 'مرتجع 2 كرتونة من فاتورة فيها 1 اتقبل — السقف مش شغال على سطر الكرتونة.';
  exception
    when check_violation then
      null;  -- المتوقع: السقف رفض
  end;

  -- (9) مرتجع كامل: كل مكوّن بيرجع بتكلفته المتجمّدة وقت البيع
  insert into public.sale_returns (
    company_id, branch_id, sale_id, status, refund_method, total, created_by
  ) values (
    v_member.company_id, v_branch, v_sale, 'draft', 'none', 100, v_member.user_id
  ) returning id into v_ret;

  insert into public.sale_return_items (
    company_id, return_id, sale_item_id, product_id, unit_id, quantity, unit_price, line_total
  ) values (
    v_member.company_id, v_ret, v_item, v_carton, v_unit, 1, 100, 100
  );

  update public.sale_returns set status = 'confirmed' where id = v_ret;

  select coalesce(sum(sm.quantity), 0) into v_qty
    from public.stock_movements sm
   where sm.reference_type = 'sale_return'
     and sm.reference_id = v_ret
     and sm.product_id = v_comp_a;

  if v_qty <> 2 then
    raise exception 'المرتجع الكامل المفروض يرجّع 2 من المكوّن أ، رجّع %', v_qty;
  end if;

  select coalesce(sum(sm.quantity), 0) into v_qty
    from public.stock_movements sm
   where sm.reference_type = 'sale_return'
     and sm.reference_id = v_ret
     and sm.product_id = v_comp_b;

  if v_qty <> 3 then
    raise exception 'المرتجع الكامل المفروض يرجّع 3 من المكوّن ب، رجّع %', v_qty;
  end if;

  select max(sm.unit_cost) into v_cost
    from public.stock_movements sm
   where sm.reference_type = 'sale_return'
     and sm.reference_id = v_ret
     and sm.product_id = v_comp_a;

  if v_cost <> 5 then
    raise exception 'المرتجع رجّع بتكلفة % بدل التكلفة المتجمّدة 5.', v_cost;
  end if;

  select count(*) into v_count
    from public.stock_movements sm
   where sm.reference_type = 'sale_return'
     and sm.reference_id = v_ret
     and sm.product_id = v_carton;

  if v_count <> 0 then
    raise exception 'الكرتونة نفسها اتعملها % حركة مخزون في المرتجع، المفروض صفر.', v_count;
  end if;

  raise notice 'كل فحوصات الكرتونة المشكّلة نجحت (فاتورة %).', v_sale;
end;
$$;

rollback;
