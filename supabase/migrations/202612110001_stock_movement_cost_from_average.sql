-- ============================================================================
-- Migration : 202612110001_stock_movement_cost_from_average.sql
-- Purpose   : Record the COST of a sold/returned unit on stock_movements,
--             instead of the selling price.
--
-- Why: the sale and sale-cancel paths in
-- 202610060001_create_customers_and_sales.sql (apply_sale_status_change) write
-- sale_out / return_in movements with `unit_cost = v_item.unit_price`, i.e. the
-- price the customer paid. Every profit report that sums
-- stock_movements.unit_cost therefore computed revenue - revenue = zero gross
-- profit, and any cost-based report built on this ledger was wrong.
--
-- Fix: a BEFORE INSERT trigger on stock_movements sets unit_cost for the two
-- movement types produced by the sales path to the moving average cost of the
-- product at that branch, falling back to products.cost_price when no average
-- exists yet (product never received, or average still 0).
--
-- Note: this only affects movements written AFTER the trigger exists. Rows
-- already in the ledger keep the selling price they were written with, so
-- reports over past periods stay wrong until (if ever) they are recomputed.
--
-- Safe to re-run. No table/column change; no data rewrite.
-- ============================================================================

create or replace function public.set_stock_movement_cost_from_average()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_avg numeric(15,4);
begin
  -- Which movements are corrected:
  --   * return_in — stock coming back from a customer.
  --   * sale_out  — but only the one the SALES path writes
  --                 (reference_type = 'sale'). Cancelling a PURCHASE also
  --                 writes a sale_out, and that one must keep the purchase
  --                 cost it was created with, not the moving average.
  -- Everything else is left exactly as it was sent.
  if not (
       new.movement_type = 'return_in'
       or (new.movement_type = 'sale_out' and new.reference_type = 'sale')
     ) then
    return new;
  end if;

  -- Moving average at the movement's own branch. The AFTER INSERT trigger
  -- (apply_stock_movement) creates the balance row if it is missing, so on the
  -- very first movement of a product this select yields NULL.
  select average_cost
    into v_avg
    from public.inventory_balances
   where branch_id  = new.branch_id
     and product_id = new.product_id;

  if v_avg is null or v_avg = 0 then
    select cost_price
      into v_avg
      from public.products
     where id = new.product_id;
  end if;

  new.unit_cost := coalesce(v_avg, 0);
  return new;
end;
$$;

comment on function public.set_stock_movement_cost_from_average() is
  'BEFORE INSERT: sets stock_movements.unit_cost for sale_out/return_in to the branch moving average (fallback products.cost_price). SECURITY DEFINER.';

drop trigger if exists trg_stock_movements_cost_from_average
  on public.stock_movements;

create trigger trg_stock_movements_cost_from_average
before insert on public.stock_movements
for each row
execute function public.set_stock_movement_cost_from_average();
