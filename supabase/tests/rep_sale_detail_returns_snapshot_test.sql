-- ============================================================================
-- Test      : rep_sale_detail_returns_snapshot_test.sql
-- Purpose   : يثبت إن اللي **العميل بيشوفه** فيه أرقام الرصيد.
--
--             الباج اللي طارق شافه على INV-2026-5356: الصف في القاعدة كامل
--             (previous_balance / total_required / paid_at_sale / new_balance /
--             balance_snapshot_at)، لكن شاشة الفاتورة والإيصال في تطبيق المندوب
--             بيقروا من get_rep_sale_detail، والدالة دي ما كانتش بترجّع الخمس
--             حقول — فالتطبيق يستقبل null ويعرض «أرقام الرصيد مش محفوظة».
--
--             الاختبار بيعمل اللي التطبيق بيعمله بالحرف: بيعة من create_rep_sale،
--             وبعدها نداء get_rep_sale_detail وفحص الـjsonb اللي راجع — مش الصف
--             من الجدول. كله في معاملة وترجيع.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f rep_sale_detail_returns_snapshot_test.sql
--
-- المتوقع بعد ميجريشن 202612160915: «نجح: تفاصيل الفاتورة اللي بترجع للتطبيق
-- فيها أرقام الرصيد».
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_rep      record;
  v_product  record;
  v_customer uuid;
  v_balance  numeric;
  v_sale_id  uuid;
  v_detail   jsonb;
  v_row      record;
  v_client   uuid := gen_random_uuid();
begin
  -- (1) مندوب عنده عهدة فيها صنف برصيد
  for v_rep in
    select sr.id, sr.user_id, sr.company_id, sr.branch_id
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
      select c.product_id, c.default_unit_id, c.default_price
        into v_product
        from public.get_rep_pos_catalogue(v_rep.company_id, v_rep.branch_id) c
       where c.stock_qty >= 1 and c.default_price > 0
       order by c.stock_qty desc
       limit 1;
    exception
      when others then v_product := null;
    end;
    exit when v_product.product_id is not null;
  end loop;

  if v_product.product_id is null then
    raise exception 'مفيش مندوب عنده صنف برصيد في عهدته. الاختبار محتاج واحد.';
  end if;

  select c.id into v_customer
    from public.customers c
   where c.company_id = v_rep.company_id
   order by c.created_at desc
   limit 1;
  if v_customer is null then
    raise exception 'مفيش عميل في الشركة %.', v_rep.company_id;
  end if;

  v_balance := public.customer_balance_expected(v_customer);

  -- (2) بيعة حقيقية بنفس RPC التطبيق
  v_sale_id := public.create_rep_sale(
    v_rep.company_id,
    v_client,
    jsonb_build_object(
      'customer_id', v_customer,
      'discount', 0,
      'paid_amount', 0,
      'notes', 'اختبار تفاصيل الفاتورة',
      'items', jsonb_build_array(jsonb_build_object(
        'product_id', v_product.product_id,
        'unit_id', v_product.default_unit_id,
        'quantity', 1,
        'unit_price', v_product.default_price
      ))
    )
  );

  -- (3) الصف في القاعدة (مرجع للمقارنة)
  select total, previous_balance, total_required, paid_at_sale, new_balance,
         balance_snapshot_at
    into v_row
    from public.sales where id = v_sale_id;

  if v_row.balance_snapshot_at is null then
    raise exception 'الصف نفسه من غير snapshot — دي مشكلة حفظ، مش مشكلة عرض.';
  end if;

  -- (4) اللي التطبيق بيستقبله بالحرف
  v_detail := public.get_rep_sale_detail(v_sale_id, v_rep.company_id);

  if v_detail is null then
    raise exception 'get_rep_sale_detail رجّعت null للفاتورة %.', v_sale_id;
  end if;

  if (v_detail->>'balance_snapshot_at') is null then
    raise exception 'تفاصيل الفاتورة اللي راجعة للتطبيق مفيهاش balance_snapshot_at — وده اللي بيخلي الشاشة تقول «أرقام الرصيد مش محفوظة».';
  end if;

  if (v_detail->>'previous_balance') is null
     or (v_detail->>'total_required') is null
     or (v_detail->>'paid_at_sale') is null
     or (v_detail->>'new_balance') is null then
    raise exception 'تفاصيل الفاتورة ناقصة حقول: رصيد سابق % · مطلوب % · مدفوع % · جديد %',
      v_detail->>'previous_balance', v_detail->>'total_required',
      v_detail->>'paid_at_sale', v_detail->>'new_balance';
  end if;

  if (v_detail->>'previous_balance')::numeric <> v_row.previous_balance
     or (v_detail->>'total_required')::numeric <> v_row.total_required
     or (v_detail->>'paid_at_sale')::numeric <> v_row.paid_at_sale
     or (v_detail->>'new_balance')::numeric <> v_row.new_balance then
    raise exception 'الأرقام اللي راجعة للتطبيق مختلفة عن الصف: % مقابل %',
      v_detail, row_to_json(v_row);
  end if;

  raise notice 'الفاتورة %: رصيد سابق % · مطلوب % · مدفوع % · جديد %',
    v_sale_id, v_detail->>'previous_balance', v_detail->>'total_required',
    v_detail->>'paid_at_sale', v_detail->>'new_balance';
  raise notice 'نجح: تفاصيل الفاتورة اللي بترجع للتطبيق فيها أرقام الرصيد.';
end $$;

rollback;
