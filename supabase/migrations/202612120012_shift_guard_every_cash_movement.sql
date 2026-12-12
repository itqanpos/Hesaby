-- ============================================================================
-- Migration : 202612120012_shift_guard_every_cash_movement.sql
-- Purpose   : Every cash movement belongs to a shift, whatever created it.
--
-- The guard from 202612080007 stamped shift_id only for source types
-- 'sale', 'sale_return' and 'manual'. Everything else walked past it:
--
--   customer_payment  a cash collection from a customer
--   expense           a cash expense
--   salary            a salary paid in cash
--   advance           an advance paid to an employee
--   supplier_payment  a cash payment to a supplier
--
-- Those rows reached the drawer with shift_id NULL, so the shift report and
-- the expected closing balance never saw them: a 300 collection and a 200 cash
-- expense left a 100 difference that was not really there.
--
-- The rule (owner's decision, 2026-12-12): one rule for every cash movement,
-- no exceptions. Cash moves only inside an open shift; with no open shift, or
-- with one left open from an earlier day, the movement is refused with
-- shift_required and the app says «افتح وردية». Nothing is recorded silently.
--
-- What stays outside the drawer, on purpose:
--   * non-cash accounts (card, bank, InstaPay). Their movement is still
--     recorded on their own account, it just is not a drawer movement, so the
--     guard leaves it alone.
--   * a repair or an import that must write historical cash on purpose, which
--     stands the guard down for its own transaction with
--         select set_config('hesaby.cash_shift_guard', 'off', true);
--
-- The compensating-movement exemption is gone too: a cancellation is a cash
-- movement like any other and books into the shift the person cancelling has
-- open right now (see 202612120001_cancel_reversal_shift_and_label.sql, which
-- sends that shift explicitly; with this guard it is checked rather than
-- trusted).
--
-- Provenance: the body is the live definition (dumped 2026-12-12) with the
-- source-type whitelist and the reversal exemption removed. Nothing else
-- changed. No table or column change, no data rewrite.
-- Safe to re-run.
-- ============================================================================

create or replace function public.trg_cash_transactions_require_open_shift()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_account_type text;
  v_actor        uuid;
  v_shift_id     uuid;
  v_shift_day    date;
  v_today        date;
begin
  -- A caller that already knows the shift (a sale leg, a cancellation) sends
  -- it, and it is used as sent. The app's own sales and returns do this.
  if new.shift_id is not null then
    return new;
  end if;

  -- A repair or an import stands the guard down for its own transaction.
  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- Only the drawer. A card, bank or InstaPay movement is recorded on its own
  -- account and is not counted against a shift.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());
  v_today := (now() at time zone 'Africa/Cairo')::date;

  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is null then
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it has no open shift.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  if v_shift_day is not null and v_shift_day < v_today then
    raise exception using
      errcode = 'P0001',
      message = 'shift_previous_day_open',
      detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
      hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
  end if;

  new.shift_id := v_shift_id;
  return new;
end;
$$;

comment on function public.trg_cash_transactions_require_open_shift() is
  'Stamps every cash movement, whatever its source type, with the shift of the
   person who recorded it, and refuses it when that person has no shift open or
   has one open from an earlier day. Card, bank and InstaPay movements are not
   drawer movements and pass through untouched.';

drop trigger if exists trg_cash_transactions_require_open_shift on public.cash_transactions;

create trigger trg_cash_transactions_require_open_shift
  before insert on public.cash_transactions
  for each row
  execute function public.trg_cash_transactions_require_open_shift();


-- ----------------------------------------------------------------------------
-- Post-run check (by hand, not part of the migration)
--
--   select pg_get_functiondef('public.trg_cash_transactions_require_open_shift'::regproc);
--   -- the body must have no "source_type not in" line and no "reversal_of" line
--
--   -- movements that still sit outside any shift, by source:
--   select source_type, count(*)
--     from public.cash_transactions
--    where shift_id is null
--    group by source_type
--    order by 2 desc;
--
-- Expected after the change: no new rows. The rows already there stay as they
-- are; this migration rewrites nothing.
-- ============================================================================
