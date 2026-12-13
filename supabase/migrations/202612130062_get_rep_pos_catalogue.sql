-- 202612130062_get_rep_pos_catalogue.sql
--
-- تطبيق المندوب بينادي public.get_rep_pos_catalogue(p_company_id, p_branch_id)
-- من pos_repository.dart، والدالة دي **مش موجودة على الإنتاج** (اتأكد من pg_proc:
-- فيه get_pos_catalogue و get_pos_customers بس). يعني الكتالوج في التطبيق
-- بيفشل وقت التشغيل، مش بس ناقص جسم.
--
-- الدالة دي بترجّع نفس أعمدة get_pos_catalogue بنفس الترتيب بالحرف، عشان
-- PosProduct.fromJson في التطبيق ما يتغيرش، والفرق الوحيد إن stock_qty بتيجي
-- من رصيد عهدة المندوب (warehouse_balances لمخزن sales_reps.warehouse_id)
-- بدل رصيد الفرع (inventory_balances)، والأصناف اللي مش في العهدة أو رصيدها
-- صفر بتخرج من النتيجة.
--
-- قرار محمد: المرتجع بيرجع لعهدة المندوب، والبيع الأوفلاين لصنف مش في الكتالوج
-- المحفوظ يمنعه التطبيق، والمندوب ما يشوفش كمية الفرع — أرقامه من العهدة بس.
--
-- مندوب بلا عهدة (warehouse_id فاضي) أو مستخدم مش مندوب أصلًا (مدير بيفتح
-- نقطة البيع): الدالة بترجّع كتالوج الفرع بالظبط زي get_pos_catalogue،
-- فمندوب بلا عهدة يفضل يبيع من المخزن.

begin;

create or replace function public.get_rep_pos_catalogue(
  p_company_id uuid,
  p_branch_id uuid
)
returns table (
  product_id uuid,
  product_name text,
  default_unit_id uuid,
  default_unit_name text,
  default_price numeric,
  min_price numeric,
  max_price numeric,
  barcode text,
  sku text,
  stock_qty numeric,
  extra_units jsonb
)
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_rep uuid;
  v_wh  uuid;
begin
  -- نفس فحص العضوية اللي في get_pos_catalogue، قبل أي قراءة.
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- المندوب الحالي: current_sales_rep_id بيرجّع sales_reps.id لمستخدم
  -- مسجل دخول ونشط، أو null لو المستخدم مش مندوب في الشركة دي.
  v_rep := public.current_sales_rep_id(p_company_id);

  if v_rep is not null then
    select sr.warehouse_id into v_wh
      from public.sales_reps sr
     where sr.id = v_rep;
  end if;

  -- مندوب بلا عهدة (أو مستخدم مش مندوب): كتالوج الفرع زي ما هو.
  if v_wh is null then
    return query
      select c.product_id, c.product_name, c.default_unit_id, c.default_unit_name,
             c.default_price, c.min_price, c.max_price, c.barcode, c.sku,
             c.stock_qty, c.extra_units
        from public.get_pos_catalogue(p_company_id, p_branch_id) as c;
    return;
  end if;

  return query
    select
      p.id,
      p.name,
      p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price,
      p.max_selling_price,
      p.barcode,
      p.sku,
      wb.quantity_on_hand,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id,
          'unit_id', pu.unit_id,
          'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from public.product_units pu
        join public.units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb)
    from public.warehouse_balances wb
    join public.products p
      on p.id = wb.product_id
     and p.company_id = p_company_id
     and p.is_active = true
    left join public.units du on du.id = p.default_unit_id
    where wb.warehouse_id = v_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end;
$function$;

-- التطبيق بيناديها كـauthenticated. السحب من public و anon زي 061: الدالة
-- بتقرا رصيد مخزن، مفيش سبب إن anon يقدر ينفّذها.
revoke all on function public.get_rep_pos_catalogue(uuid, uuid) from public, anon;
grant execute on function public.get_rep_pos_catalogue(uuid, uuid)
  to authenticated, service_role;

commit;
