-- ============================================================================
-- Migration : 202612130054_guard_rep_custody_sale_items.sql
-- Purpose   : Refuse a sale line that the rep's custody cannot cover, with a
--             message the rep can act on, instead of letting the custody
--             balance go negative.
--
-- Why
--   The stock movement for a rep sale is routed to the rep's custody warehouse
--   (migration 202612120021), and the balance trigger deliberately does not
--   touch `inventory_balances` for a custody warehouse. Nothing, however,
--   checks the custody balance before the line is written: a rep could sell a
--   product he does not carry at all, the sale succeeded, the custody balance
--   went negative and a row landed in `stock_negative_review` — a table nobody
--   reads. The screen fix (migration 053) hides those products, but the API
--   still accepted them, including a sale queued offline on an older
--   catalogue.
--
-- Scope
--   * Only sales that carry a `sales_rep_id` whose rep has a custody
--     warehouse. A rep without custody, and every non-rep sale, is untouched.
--   * Quantity is compared in the product's base unit, through
--     `unit_conversion_factor`, the same conversion the stock movement uses.
--   * Lines already written on the same invoice for the same product are
--     counted, so a sale split across lines cannot slip past the check.
--
-- Messages (Arabic, shown to the rep as-is)
--   CUSTODY_ITEM_NOT_CARRIED: الصنف «X» مش في عهدتك
--   CUSTODY_INSUFFICIENT:     عندك 3 بس من «X»
--
-- What this does not do
--   * It writes no data and moves no balance.
--   * It does not touch historical sales or existing negative balances.
--   * It does not change the cash side of a shift.
--
-- Safe to run more than once.
-- ============================================================================

begin;

create or replace function public.guard_rep_custody_sale()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_rep_id uuid;
  v_wh uuid;
  v_factor numeric;
  v_need numeric;
  v_have numeric;
  v_name text;
begin
  select s.sales_rep_id into v_rep_id
    from public.sales s
   where s.id = new.sale_id;

  if v_rep_id is null then
    return new;
  end if;

  select sr.warehouse_id into v_wh
    from public.sales_reps sr
   where sr.id = v_rep_id
     and sr.company_id = new.company_id;

  -- No custody warehouse: this rep sells from the branch, exactly as before.
  if v_wh is null then
    return new;
  end if;

  v_factor := coalesce(
    public.unit_conversion_factor(new.product_id, new.unit_id), 1
  );

  -- This line plus any line already written on the same invoice for the same
  -- product.
  select v_factor * new.quantity
         + coalesce(sum(
             si.quantity * coalesce(
               public.unit_conversion_factor(si.product_id, si.unit_id), 1
             )
           ), 0)
    into v_need
    from public.sale_items si
   where si.sale_id = new.sale_id
     and si.product_id = new.product_id;

  select coalesce(wb.quantity_on_hand, 0) into v_have
    from public.warehouse_balances wb
   where wb.warehouse_id = v_wh
     and wb.product_id = new.product_id
     and wb.company_id = new.company_id;

  v_have := coalesce(v_have, 0);

  if v_have <= 0 then
    select p.name into v_name from public.products p where p.id = new.product_id;
    raise exception 'CUSTODY_ITEM_NOT_CARRIED: الصنف «%» مش في عهدتك',
      coalesce(v_name, new.product_id::text)
      using errcode = 'P0001';
  end if;

  if v_need > v_have then
    select p.name into v_name from public.products p where p.id = new.product_id;
    raise exception 'CUSTODY_INSUFFICIENT: عندك % بس من «%»',
      trim(to_char(v_have, 'FM999999990.99')),
      coalesce(v_name, new.product_id::text)
      using errcode = 'P0001';
  end if;

  return new;
end;
$function$;

drop trigger if exists trg_sale_items_guard_rep_custody on public.sale_items;
create trigger trg_sale_items_guard_rep_custody
before insert on public.sale_items
for each row
execute function public.guard_rep_custody_sale();

notify pgrst, 'reload schema';

commit;
