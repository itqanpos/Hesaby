-- ============================================================================
-- admin_list_warehouse_stock: report the WAREHOUSE's own quantity
--
-- The transfer dialog limits a transfer by the number it shows as «المتاح».
-- For a main or branch warehouse the function returned `inventory_balances`,
-- which is the whole branch: one warehouse showed 26,971 while the stock in
-- that warehouse was 6,333, so the dialog refused a valid transfer and, on a
-- multi-warehouse branch, would have allowed a transfer larger than the
-- warehouse held.
--
-- `quantity_on_hand` is now the warehouse's own balance (the same view the
-- rep-custody path already used: `warehouse_balances`, a rollup of
-- `stock_movements` by warehouse). The branch total stays available as the new
-- `branch_quantity_on_hand` column so the screen can show it underneath.
--
-- The return type gains a column, so the function is dropped and recreated.
-- ============================================================================

drop function if exists public.admin_list_warehouse_stock(uuid, uuid);

create function public.admin_list_warehouse_stock(
  p_company_id uuid,
  p_warehouse_id uuid
)
returns table (
  product_id uuid,
  product_name text,
  sku text,
  unit_id uuid,
  unit_name text,
  quantity_on_hand numeric,
  branch_quantity_on_hand numeric
)
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_kind text;
  v_branch_id uuid;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  select kind, branch_id into v_kind, v_branch_id
  from warehouses where id = p_warehouse_id and company_id = p_company_id;

  return query
    select p.id,
           p.name,
           p.sku,
           p.default_unit_id,
           u.name,
           coalesce(wb.quantity_on_hand, 0)::numeric as quantity_on_hand,
           case
             when v_branch_id is null then null
             else coalesce((
               select sum(ib.quantity_on_hand)
               from inventory_balances ib
               where ib.branch_id = v_branch_id
                 and ib.company_id = p_company_id
                 and ib.product_id = p.id
             ), 0)::numeric
           end as branch_quantity_on_hand
    from products p
    left join units u on u.id = p.default_unit_id
    left join warehouse_balances wb
      on wb.warehouse_id = p_warehouse_id
     and wb.company_id = p_company_id
     and wb.product_id = p.id
    where p.company_id = p_company_id
      and coalesce(wb.quantity_on_hand, 0) <> 0
    order by p.name;
end $function$;

comment on function public.admin_list_warehouse_stock(uuid, uuid) is
  'Stock in one warehouse (quantity_on_hand = that warehouse only) plus the '
  'branch total in branch_quantity_on_hand. The transfer dialog limits by '
  'quantity_on_hand.';

-- `drop function` + `create function` hands EXECUTE back to PUBLIC, so the
-- revokes are explicit here as well as in the default privileges.
revoke execute on function public.admin_list_warehouse_stock(uuid, uuid)
  from public, anon;
grant execute on function public.admin_list_warehouse_stock(uuid, uuid)
  to authenticated;
