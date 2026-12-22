-- ============================================================================
-- Migration : 202612212110_rep_pos_catalogue_include_zero.sql
-- Purpose   : «عهدتي» في تطبيق المندوب تعرض الصنف اللي رصيده صفر بشارة
--             «خلص» بدل ما يختفي من القايمة.
--
-- المشكلة (2026-12-21): مندوب باع آخر كيس أرز، فالرصيد بقى صفر، والسطر اختفى
-- من «عهدتي» فجأة واللي شاف الشاشة افتكر إن البضاعة ضاعت. الرصيد والخصم
-- كانوا صح — الغلط إن الاختفاء مش مفهوم.
--
-- الدالة دي هي مصدر «عهدتي» فعلاً: الشاشة بتقرا `get_rep_pos_catalogue` عن
-- طريق `PosRepository.loadProducts` (مش `get_rep_own_stock` — دي مش مستخدمة
-- في التطبيق خالص).
--
-- الحل: بارامتر اختياري `p_include_zero boolean default false`. لما يبقى
-- `true` كتالوج العهدة بيرجّع كمان الصفوف اللي رصيدها صفر.
-- الافتراضي `false` = نفس السلوك القديم بالحرف، فشاشة البيع (اللي بتنادي
-- بنفس الدالة من غير البارامتر) مش بتتأثر، وأي نسخة قديمة من التطبيق كمان.
--
-- تغيير التوقيع: القديمة `(uuid, uuid)` بتتشال وتتكتب `(uuid, uuid, boolean)`.
-- النداء القديم لسه شغال لأن البارامتر الجديد له DEFAULT.
--
-- آمنة تتشغل أكتر من مرة.
-- ============================================================================

begin;

drop function if exists public.get_rep_pos_catalogue(uuid, uuid);

CREATE OR REPLACE FUNCTION public.get_rep_pos_catalogue(
  p_company_id uuid,
  p_branch_id uuid,
  p_include_zero boolean default false
)
 RETURNS TABLE(product_id uuid, product_name text, default_unit_id uuid, default_unit_name text, default_price numeric, min_price numeric, max_price numeric, barcode text, sku text, stock_qty numeric, extra_units jsonb, catalogue_source text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rep uuid;
  v_wh  uuid;
  v_kind text;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select sr.id, sr.warehouse_id
    into v_rep, v_wh
    from public.sales_reps sr
   where sr.id = public.current_sales_rep_id(p_company_id);

  -- نفس قاعدة stock_movements_fill_warehouse: لو sales_reps.warehouse_id
  -- فاضي، مخزن العهدة هو اللي مربوط بالمندوب في warehouses.
  if v_rep is not null and v_wh is null then
    select w.id into v_wh
      from public.warehouses w
     where w.company_id = p_company_id
       and w.sales_rep_id = v_rep
       and w.kind = 'rep_custody'
       and w.is_active is not false
     order by w.id
     limit 1;
  end if;

  -- ونفس قاعدة apply_stock_movement: الحركة بتتعامل معاملة العهدة بس لو
  -- المخزن نفسه kind = 'rep_custody'. أي مخزن تاني = مخزون الفرع.
  if v_wh is not null then
    select w.kind into v_kind from public.warehouses w where w.id = v_wh;
  end if;

  -- مندوب بلا عهدة (أو مستخدم مش مندوب): كتالوج مخزن الفرع، بمصدر واضح.
  if v_wh is null or v_kind is distinct from 'rep_custody' then
    return query
      select c.product_id, c.product_name, c.default_unit_id, c.default_unit_name,
             c.default_price, c.min_price, c.max_price, c.barcode, c.sku,
             c.stock_qty, c.extra_units, 'branch'::text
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
      ), '[]'::jsonb),
      'custody'::text
    from public.warehouse_balances wb
    join public.products p
      on p.id = wb.product_id
     and p.company_id = p_company_id
     and p.is_active = true
    left join public.units du on du.id = p.default_unit_id
    where wb.warehouse_id = v_wh
      and wb.company_id = p_company_id
      and (p_include_zero or wb.quantity_on_hand > 0)
    order by p.name;
end;
$function$;
revoke all on function public.get_rep_pos_catalogue(uuid, uuid, boolean) from public, anon;
grant execute on function public.get_rep_pos_catalogue(uuid, uuid, boolean)
  to authenticated, service_role;

commit;
