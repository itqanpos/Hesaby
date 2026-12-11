-- ============================================================================
-- Migration : 202612110003_fix_sale_return_ceiling_trigger.sql
-- Purpose   : Stop the ceiling trigger from silently cancelling every return
--             confirmation.
--
-- The bug: trg_sale_return_ceiling is a BEFORE UPDATE trigger, and its
-- function ended with `return null;`. In a BEFORE ROW trigger, returning NULL
-- cancels the update for that row — quietly, with no error. So every
-- `update sale_returns set status = 'confirmed'` matched the row, raised
-- nothing when the quantity was within the ceiling, and then threw the update
-- away. PostgREST answered 200 with an empty body, updated_at never moved, and
-- the app had no way to tell success from a no-op.
--
-- `return null;` is correct for the AFTER triggers in the same file (there the
-- return value is ignored); it is wrong here.
--
-- The fix: the same function, ending with `return new;`. The ceiling check
-- itself is unchanged — a return that gives back more than was sold still
-- raises check_violation.
--
-- Safe to re-run. No table or column change, no data rewrite.
-- ============================================================================

create or replace function public.trg_sale_return_check_ceiling()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_item     record;
  v_sold     numeric(15,4);
  v_returned numeric(15,4);
  v_available numeric(15,4);
begin
  for v_item in
    select product_id, sum(coalesce(quantity, 0)) as quantity
      from public.sale_return_items
     where return_id = new.id
     group by product_id
  loop
    select coalesce(sum(si.quantity), 0)
      into v_sold
      from public.sale_items si
      join public.sales s on s.id = si.sale_id
     where si.company_id  = new.company_id
       and si.product_id  = v_item.product_id
       and s.status       = 'confirmed';

    if v_sold <= 0 then
      continue;
    end if;

    select coalesce(sum(sri.quantity), 0)
      into v_returned
      from public.sale_return_items sri
      join public.sale_returns sr on sr.id = sri.return_id
     where sr.company_id  = new.company_id
       and sri.product_id = v_item.product_id
       and sr.status      = 'confirmed'
       and sr.id         <> new.id;

    v_available := v_sold - v_returned;

    if v_item.quantity > v_available then
      raise exception
        'exceeds remaining returnable quantity (product %, available %)',
        v_item.product_id, v_available
        using errcode = 'check_violation';
    end if;
  end loop;

  -- Was `return null;`, which cancelled the update. A BEFORE trigger must
  -- return the row to let it through.
  return new;
end;
$$;

comment on function public.trg_sale_return_check_ceiling() is
  'Refuses to confirm a return that gives back more of a product than was sold
   and not yet returned. BEFORE UPDATE: returns the row so the update is not
   cancelled.';

-- The trigger itself is unchanged; it already points at this function.
-- Verify after running:
--   select pg_get_functiondef('public.trg_sale_return_check_ceiling'::regproc);
--   -- the body must end with "return new;"
