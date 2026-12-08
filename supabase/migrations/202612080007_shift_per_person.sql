-- ============================================================================
-- Migration : 202612080007_shift_per_person.sql
-- Purpose   : A drawer belongs to a person, and a shift belongs to a day.
--
-- The shop's rule, in his words: cash moves only inside an open shift; the
-- shift is opened and closed by hand by the cashier or the rep; a shift left
-- open from an earlier day blocks the first cash movement of the new day
-- until it is closed with counted cash and a variance. Nothing closes itself.
--
-- What this migration changes:
--   1) shifts gains the person and the day: user_id, business_date,
--      opening_float, counted_cash, variance.
--   2) One open shift per person per company (partial unique index).
--   3) cash_open_shift_id(company, user) — the person's own open shift.
--   4) The guard on cash_transactions stamps every cash movement with the
--      shift of the person who recorded it, and refuses the movement when
--      that person has no shift open or has a shift open from an earlier day.
--
-- It is written defensively: the shifts DDL is not in this repository, so
-- every column is added with IF NOT EXISTS and the backfill only runs when
-- the source columns exist.
--
-- No money is rewritten. The only data written here is derived bookkeeping on
-- shifts rows: opening_float copied from opening_balance, and business_date
-- derived from opened_at in Africa/Cairo. Existing movements keep their
-- shift_id exactly as it was (NULL for the ones written before this rule).
--
-- Run supabase/checks/202612080007_shift_per_person.sql first: it is
-- read-only and shows the columns that already exist, the open shifts per
-- person, and any duplicate that would stop the unique index from being
-- created.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Columns
-- ----------------------------------------------------------------------------

alter table public.shifts add column if not exists user_id uuid;
alter table public.shifts add column if not exists business_date date;
alter table public.shifts add column if not exists opening_float numeric;
alter table public.shifts add column if not exists counted_cash numeric;
alter table public.shifts add column if not exists variance numeric;

alter table public.shifts alter column user_id set default auth.uid();

comment on column public.shifts.user_id is
  'The person whose drawer this shift is. One open shift per person per company.';
comment on column public.shifts.business_date is
  'The working day the shift belongs to, in Africa/Cairo. A shift from an earlier day blocks new cash until it is closed.';
comment on column public.shifts.opening_float is
  'Cash in the drawer when the shift opened. Mirrors opening_balance, which stays for older rows.';
comment on column public.shifts.counted_cash is
  'Cash the person counted at closing, typed by hand. Never computed.';
comment on column public.shifts.variance is
  'counted_cash - expected at closing. Positive means more cash than expected.';

-- Backfill only what can be derived without inventing a number.
update public.shifts s
   set opening_float = s.opening_balance
 where s.opening_float is null
   and s.opening_balance is not null;

update public.shifts s
   set business_date = (s.opened_at at time zone 'Africa/Cairo')::date
 where s.business_date is null
   and s.opened_at is not null;

-- user_id from the member who opened the shift, when the members table can
-- tell us who that is.
do $mig$
begin
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'members' and column_name = 'user_id'
  ) and exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'shifts' and column_name = 'cashier_id'
  ) then
    execute $q$
      update public.shifts s
         set user_id = m.user_id
        from public.members m
       where s.user_id is null
         and m.id = s.cashier_id
    $q$;
  end if;
end
$mig$;


-- ----------------------------------------------------------------------------
-- 2) One open shift per person
-- ----------------------------------------------------------------------------
-- Refuse to create the index over data that already violates it, and say
-- which rows to close instead of closing anything.

do $mig$
declare
  v_pairs integer;
begin
  select count(*) into v_pairs
    from (
      select company_id, user_id
        from public.shifts
       where status = 'open' and user_id is not null
       group by company_id, user_id
      having count(*) > 1
    ) d;

  if v_pairs > 0 then
    raise exception
      'There are % (company, user) pairs with more than one open shift. Close the extra ones, then run this migration again.', v_pairs
      using hint = 'select id, company_id, user_id, opened_at from public.shifts where status = ''open'' order by company_id, user_id, opened_at;';
  end if;
end
$mig$;

create unique index if not exists uniq_shifts_open_per_user
  on public.shifts (company_id, user_id)
  where status = 'open' and user_id is not null;


-- ----------------------------------------------------------------------------
-- 3) The person's own open shift
-- ----------------------------------------------------------------------------

create or replace function public.cash_open_shift_id(p_company_id uuid, p_user_id uuid)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select s.id
    from public.shifts s
   where s.company_id = p_company_id
     and s.user_id = p_user_id
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;
$$;

comment on function public.cash_open_shift_id(uuid, uuid) is
  'The open shift of one person in one company, or NULL when that person has none.';

revoke all on function public.cash_open_shift_id(uuid, uuid) from anon, public;
grant execute on function public.cash_open_shift_id(uuid, uuid) to authenticated;


-- ----------------------------------------------------------------------------
-- 4) The guard on every cash movement
-- ----------------------------------------------------------------------------
-- A repair or an import that must write historical cash movements on purpose
-- can stand down for its own transaction:
--     select set_config('hesaby.cash_shift_guard', 'off', true);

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
  if new.shift_id is not null then
    return new;
  end if;

  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- Every path that moves the shop's cash: a sale, a refund, and a manual
  -- entry typed in الخزنة. Opening and closing a shift write no cash movement
  -- at all, so nothing needs excluding for them.
  if new.source_type not in ('sale', 'sale_return', 'manual') then
    return new;
  end if;

  -- A compensating movement is undoing money that was already recorded; a
  -- cancellation must stay possible whatever the shift state.
  if (to_jsonb(new) ->> 'reversal_of') is not null then
    return new;
  end if;

  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());
  v_today := (now() at time zone 'Africa/Cairo')::date;

  select s.id, coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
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
  'Stamps every cash movement (sale, refund, manual entry) with the shift of the person who recorded it, and refuses it when that person has no shift open or has one open from an earlier day.';

drop trigger if exists trg_cash_transactions_require_open_shift on public.cash_transactions;

create trigger trg_cash_transactions_require_open_shift
  before insert on public.cash_transactions
  for each row
  execute function public.trg_cash_transactions_require_open_shift();


-- ----------------------------------------------------------------------------
-- 5) Closing a shift: the counted cash and the variance are written together
-- ----------------------------------------------------------------------------

create or replace function public.close_shift_with_count(
  p_shift_id     uuid,
  p_counted_cash numeric,
  p_notes        text default null
)
returns public.shifts
language plpgsql
security definer
set search_path = public
as $$
declare
  v_shift    public.shifts;
  v_movement numeric;
  v_expected numeric;
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  if v_shift.status <> 'open' then
    raise exception using errcode = 'P0001', message = 'shift_already_closed';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception using errcode = 'P0001', message = 'counted_cash_required';
  end if;

  select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
    into v_movement
    from public.cash_transactions ct
   where ct.shift_id = p_shift_id;

  v_expected := coalesce(v_shift.opening_float, v_shift.opening_balance, 0) + v_movement;

  update public.shifts
     set status                  = 'closed',
         closed_at               = now(),
         opening_float           = coalesce(v_shift.opening_float, v_shift.opening_balance, 0),
         counted_cash            = p_counted_cash,
         expected_closing_balance = v_expected,
         actual_closing_balance  = p_counted_cash,
         variance                = p_counted_cash - v_expected,
         notes                   = coalesce(p_notes, v_shift.notes)
   where id = p_shift_id
  returning * into v_shift;

  return v_shift;
end;
$$;

comment on function public.close_shift_with_count(uuid, numeric, text) is
  'Closes one shift with the cash the person counted, and stores the variance against the expected drawer. The variance is never computed away.';

revoke all on function public.close_shift_with_count(uuid, numeric, text) from anon, public;
grant execute on function public.close_shift_with_count(uuid, numeric, text) to authenticated;
