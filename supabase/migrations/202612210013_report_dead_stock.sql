-- 202612210013_report_dead_stock.sql
-- ٢ توقيعها اتغيّر — report_dead_stock(p_company_id uuid, p_branch_id uuid, p_cutoff timestamp with time zone, p_warehouse_id uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

-- التوقيع القديم اللي في الريبو مش موجود على الحي. لازم يتشال الأول،
-- وإلا هيفضل overload قديم شغال جنب الجديد.
drop function if exists public.report_dead_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_cutoff timestamp with time zone DEFAULT NULL::timestamp with time zone, p_warehouse_id uuid DEFAULT NULL::uuid);

CREATE OR REPLACE FUNCTION public.report_dead_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_cutoff timestamp with time zone DEFAULT NULL::timestamp with time zone, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, stock_value numeric, last_sold_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with q as (
    select ws.product_id, sum(ws.quantity_on_hand) as qty
      from public.warehouse_balances ws
     where p_warehouse_id is not null
       and ws.company_id = p_company_id
       and ws.warehouse_id = p_warehouse_id
     group by ws.product_id
    union all
    select ib.product_id, sum(ib.quantity_on_hand) as qty
      from public.inventory_balances ib
     where p_warehouse_id is null
       and ib.company_id = p_company_id
       and ib.quantity_on_hand > 0
       and (p_branch_id is null or ib.branch_id = p_branch_id)
     group by ib.product_id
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
    select q.product_id, q.qty, q.qty * coalesce(c.avg_cost, 0) as val
      from q q
      left join cost c on c.product_id = q.product_id
     where q.qty > 0
  ),
  last_sold as (
    select i.product_id, max(s.sale_date) as sold_at
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
     group by i.product_id
  )
  select b.product_id,
         b.qty,
         b.val,
         ls.sold_at
    from b
    left join last_sold ls on ls.product_id = b.product_id
   where p_cutoff is null
      or ls.sold_at is null
      or ls.sold_at < p_cutoff
   order by b.val desc;
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.report_dead_stock(uuid, uuid, timestamptz, uuid) from public, anon;
grant execute on function public.report_dead_stock(uuid, uuid, timestamptz, uuid) to authenticated, service_role;

-- md5(prosrc) على الحي: 3e20c5430abb281da14ea8631793882d
