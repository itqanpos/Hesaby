-- 202612210015_report_stock_valuation.sql
-- ٢ توقيعها اتغيّر — report_stock_valuation(p_company_id uuid, p_branch_id uuid, p_warehouse_id uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

-- التوقيع القديم اللي في الريبو مش موجود على الحي. لازم يتشال الأول،
-- وإلا هيفضل overload قديم شغال جنب الجديد.
drop function if exists public.report_stock_valuation(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_warehouse_id uuid DEFAULT NULL::uuid);

CREATE OR REPLACE FUNCTION public.report_stock_valuation(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, average_cost numeric, total_value numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  -- من غير مخزن: نفس التنفيذ الحالي بالحرف (الرقم ما يتغيّرش).
  if p_warehouse_id is null then
    return query
    select s.product_id, s.quantity_on_hand, s.average_cost, s.stock_value
      from public.stock_on_hand_by_product(p_company_id, p_branch_id) s
     order by s.stock_value desc;
    return;
  end if;

  -- مع مخزن: الكمية من رصيد المخزن، ومتوسط التكلفة لسه على مستوى الفرع
  -- (هو الرقم المحاسبي الوحيد اللي بنحتفظ بيه).
  return query
  with qty as (
    select ws.product_id, sum(ws.quantity_on_hand) as q
      from public.warehouse_balances ws
     where ws.company_id = p_company_id
       and ws.warehouse_id = p_warehouse_id
     group by ws.product_id
  ),
  cost as (
    select x.product_id,
           case when sum(x.quantity_on_hand) > 0
                then sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) / sum(x.quantity_on_hand)
                else 0 end as avg_cost
      from public.inventory_balances x
     where x.company_id = p_company_id
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  b as (
    select q.product_id,
           q.q as qty,
           q.q * coalesce(c.avg_cost, 0) as val
      from qty q
      left join cost c on c.product_id = q.product_id
     where q.q > 0
  )
  select b.product_id,
         b.qty,
         case when b.qty > 0 then b.val / b.qty else 0 end,
         b.val
    from b
   order by b.val desc;
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.report_stock_valuation(uuid, uuid, uuid) from public, anon;
grant execute on function public.report_stock_valuation(uuid, uuid, uuid) to authenticated, service_role;

-- md5(prosrc) على الحي: 9b39d54e0bf28617845502a2f7a79771
