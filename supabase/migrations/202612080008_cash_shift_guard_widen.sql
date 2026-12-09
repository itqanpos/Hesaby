-- ============================================================================
-- Migration : 202612080008_cash_shift_guard_widen.sql
-- Purpose   : Make the cash-movement guard attach every drawer movement to the
--             open shift, whatever its source type, and decide "is this cash?"
--             by the account instead of by a list of source types.
--
-- Why      : 202612080007 stamped shift_id only for source_type in
--             ('sale','sale_return','manual'). The live test on 2026-12-09
--             showed a POS cash sale that saved with shift_id NULL: الخزنة saw
--             the movement, the shift report saw nothing, expected stayed at
--             the opening float and the variance was wrong (+65 instead of
--             +35). Two things can make the old guard pass a movement through
--             unstamped: a source type outside its list, or an account whose
--             type is not literally 'cash'. This migration removes both
--             failure modes.
--
-- What it changes:
--   1) The guard decides by the account: card, bank, instapay, wallet,
--      cheque and "other" accounts are not drawer money; anything else
--      (including a NULL type) is.
--   2) A cash movement is attached to the person's open shift whenever there
--      is one, for every source type. The paths that take money across the
--      counter are refused when there is no open shift or the open shift is
--      from an earlier day: sale, sale_return, manual, and customer_payment
--      (a cash collection is cash the cashier received, so it belongs to his
--      shift exactly like a sale — the owner's decision on 2026-12-09).
--      A supplier payment or any future cash source is attached when possible
--      and is never blocked, so a back-office entry cannot be stopped by a
--      rule about the drawer.
--   3) A shift that still carries only the old cashier column can be found
--      (user_id is null and cashier_id = the actor), so a shift opened before
--      202612080007 does not make every movement unattached.
--
-- What it does NOT change:
--   * No money is written, moved or deleted. No amount, direction, account or
--     category is touched.
--   * Compensating movements (reversal_of is not null) are still exempt, so
--     cancelling a sale or a return stays possible.
--   * The repair/import escape moves to a new key, so a value left behind on
--     the old one can never switch the guard off again:
--         select set_config('hesaby.cash_shift_guard_off', 'on', true);
--     It is transaction-local on purpose; never set it on a database or a
--     role, which is what happened here (see section 0).
--   * Refusals keep the same codes and messages the app already maps
--     (shift_required, shift_previous_day_open).
--
-- Safe to run more than once. Run the read-only check first:
--   supabase/checks/202612080008_cash_shift_guard.sql
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 0) Report and clear a guard switch left on the database or on a role
-- ----------------------------------------------------------------------------
-- 202612080007 read `hesaby.cash_shift_guard`. A value stored with
-- `alter database ... set` or `alter role ... set` applies to every new
-- connection, so one forgotten line switches the guard off for everybody and
-- every movement passes unstamped. That matches what the live test showed:
-- both triggers enabled, a cash sale on a cash account, and shift_id NULL.
-- The guard below reads a different key, so a leftover value is inert from now
-- on; this block reports it and clears it as well.
do $guc$
declare
  r       record;
  v_found integer := 0;
begin
  raise notice 'this session: hesaby.cash_shift_guard = %',
    coalesce(current_setting('hesaby.cash_shift_guard', true), '(unset)');

  for r in
    select d.setdatabase,
           d.setrole,
           d.setconfig,
           db.datname,
           ro.rolname
      from pg_db_role_setting d
      left join pg_database db on db.oid = d.setdatabase
      left join pg_roles    ro on ro.oid = d.setrole
     where exists (
             select 1 from unnest(d.setconfig) c
              where c like 'hesaby.cash_shift_guard=%'
           )
  loop
    v_found := v_found + 1;
    raise notice 'stored guard switch: database=% role=% setting=%',
      coalesce(r.datname, '(all databases)'),
      coalesce(r.rolname, '(all roles)'),
      r.setconfig;

    begin
      if r.setdatabase <> 0 then
        execute format('alter database %I reset hesaby.cash_shift_guard', r.datname);
        raise notice 'cleared it on database %', r.datname;
      end if;
      if r.setrole <> 0 then
        execute format('alter role %I reset hesaby.cash_shift_guard', r.rolname);
        raise notice 'cleared it on role %', r.rolname;
      end if;
    exception when others then
      raise notice 'could not clear it (%): %', sqlstate, sqlerrm;
    end;
  end loop;

  if v_found = 0 then
    raise notice 'no stored hesaby.cash_shift_guard on any database or role';
  end if;
end
$guc$;

create or replace function public.trg_cash_transactions_require_open_shift()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_account_type text;
  v_is_cash      boolean;
  v_must_refuse  boolean;
  v_actor        uuid;
  v_shift_id     uuid;
  v_shift_day    date;
  v_today        date;
begin
  -- Already attached to a shift (an import, a repair, or a caller that knows
  -- the shift itself): leave it alone.
  if new.shift_id is not null then
    return new;
  end if;

  -- A repair or an import can stand the guard down for its own transaction,
  -- on a fresh key so a value left on the old one cannot switch it off:
  --   select set_config('hesaby.cash_shift_guard_off', 'on', true);
  if current_setting('hesaby.cash_shift_guard_off', true) = 'on' then
    return new;
  end if;

  -- A compensating movement is undoing money that was already recorded; a
  -- cancellation must stay possible whatever the shift state.
  if (to_jsonb(new) ->> 'reversal_of') is not null then
    return new;
  end if;

  -- Only drawer money belongs to a shift. Decide by the account, not by the
  -- source type: a card, bank, instapay or wallet account is not cash in the
  -- drawer, and any other account type (or none) is.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  v_is_cash := lower(coalesce(v_account_type, 'cash'))
               not in ('card', 'credit_card', 'bank', 'instapay', 'wallet',
                       'cheque', 'check', 'other');

  if not v_is_cash then
    return new;
  end if;

  -- The paths the shop refuses when nobody has a shift open: a sale, a refund,
  -- a movement typed by hand in الخزنة, and a cash collection from a customer
  -- (the cashier received the cash, so it is his drawer). Everything else is
  -- attached when there is an open shift and never blocked.
  v_must_refuse := new.source_type is null
                   or new.source_type in ('sale', 'sale_return', 'manual',
                                          'customer_payment');

  v_actor := coalesce(new.recorded_by, auth.uid());
  v_today := (now() at time zone 'Africa/Cairo')::date;

  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.status = 'open'
     and (
           s.user_id = v_actor
           -- a shift opened before 202612080007 may carry only cashier_id
           or (s.user_id is null
               and (to_jsonb(s) ->> 'cashier_id') = v_actor::text)
         )
   order by s.opened_at desc
   limit 1;

  if v_shift_id is null then
    if v_must_refuse then
      raise exception using
        errcode = 'P0001',
        message = 'shift_required',
        detail  = 'A cash movement was refused because the person recording it has no open shift.',
        hint    = 'Open a shift first, then repeat the operation.';
    end if;
    return new;
  end if;

  if v_shift_day is not null and v_shift_day < v_today then
    if v_must_refuse then
      raise exception using
        errcode = 'P0001',
        message = 'shift_previous_day_open',
        detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
        hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
    end if;
    return new;
  end if;

  new.shift_id := v_shift_id;
  return new;
end;
$$;

comment on function public.trg_cash_transactions_require_open_shift() is
  'Attaches every drawer cash movement to the open shift of the person who recorded it. Refuses a sale, a refund, a manual movement and a cash customer collection when that person has no shift open or has one open from an earlier day. Non-cash accounts and compensating movements are left alone.';

-- Recreate the trigger itself, so the function above is the one in force even
-- if the live database lost it.
drop trigger if exists trg_cash_transactions_require_open_shift on public.cash_transactions;

create trigger trg_cash_transactions_require_open_shift
  before insert on public.cash_transactions
  for each row
  execute function public.trg_cash_transactions_require_open_shift();

commit;

-- ----------------------------------------------------------------------------
-- Report what the database looks like right after the migration
-- ----------------------------------------------------------------------------
do $diag$
declare
  v_trigger_ok boolean;
  v_unattached integer;
  v_types      text;
begin
  select exists (
           select 1 from pg_trigger
            where tgrelid = 'public.cash_transactions'::regclass
              and tgname  = 'trg_cash_transactions_require_open_shift'
              and tgenabled <> 'D'
         )
    into v_trigger_ok;

  select count(*)
    into v_unattached
    from public.cash_transactions
   where shift_id is null
     and transaction_date >= (now() at time zone 'Africa/Cairo')::date;

  select string_agg(distinct source_type, ', ' order by source_type)
    into v_types
    from public.cash_transactions
   where transaction_date >= (now() at time zone 'Africa/Cairo')::date;

  raise notice 'guard_trigger_installed = %', v_trigger_ok;
  raise notice 'cash movements today without a shift = %', v_unattached;
  raise notice 'source types seen today = %', coalesce(v_types, '(none)');
end
$diag$;
