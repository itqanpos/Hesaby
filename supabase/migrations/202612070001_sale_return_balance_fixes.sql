-- ============================================================================
-- Migration : 202612070001_sale_return_balance_fixes.sql
-- Purpose   : Version the three customer-balance rules that until now existed
--             only in the live database.
--
-- Why this file exists
--   On 2026-12-07 the live database was patched by hand so that a credit-note
--   return can take a customer's balance below zero and so that a return
--   inserted already confirmed still moves the balance:
--     1. apply_customer_balance_adjustment() no longer raises when the result
--        would be negative.
--     2. apply_sale_return_status_change() no longer writes
--        greatest(balance - new.total, 0).
--     3. an AFTER INSERT trigger on sale_returns covers the path the
--        status-change trigger never sees.
--   None of that was in this repository, so a database rebuilt from the
--   migrations would bring the old behaviour back.
--
-- Provenance - what is exact and what is not
--   EXACT: both function bodies below are the live definitions as dumped with
--   pg_get_functiondef and pasted by the owner on 2026-12-07 at 21:17 (the
--   adjustment function) and 21:27 (the return function), with exactly the two
--   documented changes applied - the negative-balance raise removed, and
--   greatest(balance - new.total, 0) replaced by balance - new.total. Nothing
--   else in either body was touched.
--   RECONSTRUCTED: the body of the insert trigger's function. The owner
--   confirmed the trigger name (trg_sale_returns_balance_on_insert) and its
--   effect, but the live function text was never dumped, so it is rebuilt here
--   from the same balance rule. It fires only for rows inserted already
--   confirmed, so it cannot double-apply a return that later moves
--   draft -> confirmed through the status-change trigger.
--   To replace it with the live text, dump it and diff:
--     select pg_get_functiondef('public.apply_sale_return_balance_on_insert'::regproc);
--     select pg_get_triggerdef(oid) from pg_trigger
--      where tgrelid = 'public.sale_returns'::regclass and not tgisinternal;
--
-- Known drift this file makes visible (not fixed here)
--   The live return function calls public.unit_conversion_factor(...) and
--   inserts unit_id into public.stock_movements. Neither exists in this
--   repository's migrations (202610030002_create_stock_movements.sql has no
--   unit_id column). The functions below are therefore faithful to production
--   but a fresh rebuild from migrations still will not match production until
--   that drift is versioned too.
--
-- This migration is NOT applied by any automated job and must not be run as a
-- catch-up on production: it is already in effect there. Read it first.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) Customer balance adjustments may take the balance negative.
--
-- A negative balance means the shop owes the customer. The previous body raised
-- 23514 instead, which is why a correction that pushed a balance below zero
-- failed. Live text, with that one guard removed.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.apply_customer_balance_adjustment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_current_balance numeric(15,4);
  v_new_balance     numeric(15,4);
begin
  select balance
    into v_current_balance
    from public.customers
   where id = new.customer_id
   for update;

  if not found then
    raise exception 'Customer % not found', new.customer_id
      using errcode = '23503';
  end if;

  v_new_balance := v_current_balance + new.amount;
  -- Signed balance: no negative-balance guard. A negative result means
  -- the shop owes the customer.

  update public.customers
     set balance = v_new_balance
   where id = new.customer_id;

  return new;
end;
$function$;


-- ----------------------------------------------------------------------------
-- 2) A confirmed credit-note return moves the balance, with no zero floor.
--
-- Live text, with greatest(balance - new.total, 0) replaced by
-- balance - new.total. Stock movements, guards and the cancel path are
-- untouched.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.apply_sale_return_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item      record;
  v_sale_status text;
  v_factor    numeric;
begin
  if old.status = 'cancelled' then
    raise exception 'Cannot modify a cancelled return'
      using errcode = '23514';
  end if;

  if old.status = 'draft' and new.status = 'confirmed' then
    if not exists (
      select 1 from public.sale_return_items where return_id = new.id
    ) then
      raise exception 'Cannot confirm a return without items'
        using errcode = '23514';
    end if;

    if new.refund_method = 'credit_note' and new.customer_id is null then
      raise exception 'credit_note refund requires a customer'
        using errcode = '23514';
    end if;

    select status into v_sale_status
      from public.sales
     where id = new.sale_id
       and company_id = new.company_id;

    if v_sale_status != 'confirmed' then
      raise exception 'Cannot confirm a return for a non-confirmed sale'
        using errcode = '23514';
    end if;

    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'return_in', v_item.quantity * v_factor,
        'sale_return', new.id, new.created_by
      );
    end loop;

    if new.refund_method = 'credit_note' and new.customer_id is not null then
      update public.customers
         set balance = balance - new.total
       where id = new.customer_id
         and company_id = new.company_id;
    end if;

    new.confirmed_at := coalesce(new.confirmed_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'cancelled' then
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      -- Negative: taking stock back out when the return is cancelled.
      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'sale_out', -(v_item.quantity * v_factor),
        'sale_return_cancel', new.id, new.created_by
      );
    end loop;

    if old.refund_method = 'credit_note' and old.customer_id is not null then
      update public.customers
         set balance = balance + old.total
       where id = old.customer_id
         and company_id = old.company_id;
    end if;

    new.cancelled_at := coalesce(new.cancelled_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'confirmed' then
    if new.total != old.total
       or new.sale_id != old.sale_id
       or new.branch_id != old.branch_id
       or new.refund_method != old.refund_method
       or new.customer_id is distinct from old.customer_id
    then
      raise exception 'Cannot modify a confirmed return except notes'
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$;

-- ----------------------------------------------------------------------------
-- 3) A return inserted already confirmed still moves the balance.
--
-- The status-change trigger only fires on UPDATE, so a row created straight as
-- confirmed left the customer balance untouched. This trigger closes that hole
-- and fires only for rows inserted in the confirmed state, so the two triggers
-- can never apply the same return twice.
--
-- Body reconstructed - see the provenance note at the top of this file.
-- ----------------------------------------------------------------------------
create or replace function public.apply_sale_return_balance_on_insert()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
begin
  if new.status = 'confirmed'
     and new.refund_method = 'credit_note'
     and new.customer_id is not null
     and new.total > 0
  then
    update public.customers
       set balance = balance - new.total
     where id = new.customer_id
       and company_id = new.company_id;
  end if;

  return new;
end;
$function$;

drop trigger if exists trg_sale_returns_balance_on_insert
  on public.sale_returns;

create trigger trg_sale_returns_balance_on_insert
after insert on public.sale_returns
for each row
execute function public.apply_sale_return_balance_on_insert();

-- ----------------------------------------------------------------------------
-- Post-run check (by hand, not part of the migration)
--
--   select tgname, pg_get_triggerdef(oid) as def from pg_trigger
--    where tgrelid = 'public.sale_returns'::regclass and not tgisinternal;
--   select pg_get_functiondef('public.apply_sale_return_status_change'::regproc);
--   select pg_get_functiondef('public.apply_customer_balance_adjustment'::regproc);
--
-- Expected: the return function contains "balance = balance - new.total" with
-- no greatest(...), the adjustment function has no negative-balance raise, and
-- trg_sale_returns_balance_on_insert is an AFTER INSERT row trigger.
-- ----------------------------------------------------------------------------
