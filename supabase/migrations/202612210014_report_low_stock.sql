-- 202612210014_report_low_stock.sql
-- ٢ توقيعها اتغيّر — report_low_stock(p_company_id uuid, p_branch_id uuid, p_warehouse_id uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

-- التوقيع القديم اللي في الريبو مش موجود على الحي. لازم يتشال الأول،
-- وإلا هيفضل overload قديم شغال جنب الجديد.
drop function if exists public.report_low_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_warehouse_id uuid DEFAULT NULL::uuid);

CREATE OR REPLACE FUNCTION public.report_low_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, product_name text, quantity_on_hand numeric, min_stock numeric, deficit numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id, sum(x.quantity_on_hand) as qty
      from (
        select ws.product_id, ws.quantity_on_hand
          from public.warehouse_balances ws
         where p_warehouse_id is not null
           and ws.company_id = p_company_id
           and ws.warehouse_id = p_warehouse_id
        union all
        select ib.product_id, ib.quantity_on_hand
          from public.inventory_balances ib
         where p_warehouse_id is null
           and ib.company_id = p_company_id
           and ib.quantity_on_hand > 0
           and (p_branch_id is null or ib.branch_id = p_branch_id)
      ) x
     group by x.product_id
  ),
  moved as (
    -- الأصناف اللي دخلت المخزن فعلًا يوم من الأيام.
    select distinct m.product_id
      from public.stock_movements m
     where m.company_id = p_company_id
       and (p_branch_id is null or m.branch_id = p_branch_id)
  )
  select p.id,
         p.name,
         coalesce(b.qty, 0),
         coalesce(p.min_stock, 0),
         coalesce(p.min_stock, 0) - coalesce(b.qty, 0)
    from public.products p
    left join b on b.product_id = p.id
   where p.company_id = p_company_id
     and coalesce(p.is_active, true)
     and (
       -- (أ) تحت الحد الأدنى المسجّل
       (p.min_stock is not null
        and p.min_stock > 0
        and coalesce(b.qty, 0) <= p.min_stock)
       -- (ب) نفد بعد ما كان متخزن
       or (coalesce(b.qty, 0) <= 0
           and exists (select 1 from moved mv where mv.product_id = p.id))
     )
   order by coalesce(p.min_stock, 0) - coalesce(b.qty, 0) desc;
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.report_low_stock(uuid, uuid, uuid) from public, anon;
grant execute on function public.report_low_stock(uuid, uuid, uuid) to authenticated, service_role;

-- md5(prosrc) على الحي: 5c02908065721d94c09f169c8abe7505
