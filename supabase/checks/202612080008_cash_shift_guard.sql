-- ============================================================================
-- Check : 202612080008_cash_shift_guard.sql
-- Read-only. Nothing here writes, changes or deletes anything.
-- Run it before the migration to see the current state, and again after a
-- test sale to prove the movement came out attached to the shift.
-- ============================================================================

-- 1) Is the guard trigger on the table, and is it enabled?
--    tgenabled: 'O' = fires on inserts and updates, 'A' = always, 'D' = disabled.
select t.tgname,
       t.tgenabled,
       pg_get_triggerdef(t.oid) as definition
  from pg_trigger t
 where t.tgrelid = 'public.cash_transactions'::regclass
   and not t.tgisinternal
 order by t.tgname;

-- 1b) The guard function that is actually installed, so you can see which
--     source types it refuses (sale, sale_return, manual, customer_payment).
select pg_get_functiondef('public.trg_cash_transactions_require_open_shift()'::regprocedure) as guard_function;

-- 2) A guard switch left on at database or role level would silently turn the
--    guard off for every insert. Expect zero rows, and expect the session
--    value to be '(unset)'. After 202612080008 the guard reads the new key
--    hesaby.cash_shift_guard_off, so an old value can no longer switch it off,
--    but this shows whether one is still stored.
select coalesce(current_setting('hesaby.cash_shift_guard', true), '(unset)')      as old_guard_switch,
       coalesce(current_setting('hesaby.cash_shift_guard_off', true), '(unset)')  as new_guard_switch;

select d.setdatabase, d.setrole, d.setconfig,
       db.datname, ro.rolname
  from pg_db_role_setting d
  left join pg_database db on db.oid = d.setdatabase
  left join pg_roles    ro on ro.oid = d.setrole;

-- 3) Which source types actually reach the table, and how many are attached
--    to a shift. `without_shift_today` is the number that matters right now.
select source_type,
       count(*)                                                              as movements,
       count(*) filter (where shift_id is null)                              as without_shift,
       count(*) filter (where shift_id is null
                          and transaction_date >= (now() at time zone 'Africa/Cairo')::date) as without_shift_today
  from public.cash_transactions
 group by source_type
 order by movements desc;

-- 4) Which account types the unattached movements sit on. If a sale shows up
--    on a type other than 'cash', that is the reason it was never stamped.
select a.type  as account_type,
       t.source_type,
       count(*) as without_shift,
       min(t.transaction_date) as oldest,
       max(t.transaction_date) as newest
  from public.cash_transactions t
  left join public.cash_accounts a on a.id = t.account_id
 where t.shift_id is null
 group by a.type, t.source_type
 order by without_shift desc;


-- 4b) Movements from the last two days whose shift is not the recorder's own
--     shift for that day: the damage the hand-made trg_auto_assign_shift did.
--     Expect zero rows after the repair in supabase/repairs/.
select t.id,
       t.transaction_date,
       t.source_type,
       t.direction,
       t.amount,
       t.recorded_by,
       t.shift_id,
       s.user_id                          as shift_owner,
       coalesce(s.business_date,
                (s.opened_at at time zone 'Africa/Cairo')::date) as shift_day,
       (t.transaction_date at time zone 'Africa/Cairo')::date     as movement_day
  from public.cash_transactions t
  left join public.shifts s on s.id = t.shift_id
 where t.recorded_by is not null
   and t.transaction_date >= now() - interval '2 days'
   and (
         t.shift_id is null
         or s.id is null
         or s.user_id is distinct from t.recorded_by
         or coalesce(s.business_date,
                     (s.opened_at at time zone 'Africa/Cairo')::date)
            is distinct from (t.transaction_date at time zone 'Africa/Cairo')::date
       )
 order by t.transaction_date desc;

-- 5) The open shifts right now, one row per person.
select company_id, user_id, id, status, business_date, opened_at
  from public.shifts
 where status = 'open'
 order by company_id, opened_at;

-- 6) The newest movements with the shift they point at. Run this after a test
--    sale: shift_id must not be null, and shift_opened_at must be the shift
--    the person had open.
select t.id,
       t.transaction_date,
       t.source_type,
       t.direction,
       t.amount,
       a.type as account_type,
       t.shift_id,
       s.opened_at as shift_opened_at,
       s.status    as shift_status,
       s.business_date
  from public.cash_transactions t
  left join public.cash_accounts a on a.id = t.account_id
  left join public.shifts s        on s.id = t.shift_id
 order by t.transaction_date desc
 limit 15;

-- 7) Per-shift totals as the shift report sees them: the drawer expectation
--    is the opening float plus the movements attached to that shift.
select s.id                as shift_id,
       s.status,
       s.opened_at,
       s.closed_at,
       coalesce(s.opening_float, s.opening_balance, 0) as opening_float,
       coalesce(sum(case when t.direction = 'in' then t.amount else -t.amount end), 0) as movement,
       coalesce(s.opening_float, s.opening_balance, 0)
         + coalesce(sum(case when t.direction = 'in' then t.amount else -t.amount end), 0) as expected_now,
       s.expected_closing_balance as expected_stored,
       s.counted_cash,
       s.variance
  from public.shifts s
  left join public.cash_transactions t on t.shift_id = s.id
 where s.opened_at >= now() - interval '2 days'
 group by s.id, s.status, s.opened_at, s.closed_at, s.opening_float,
          s.opening_balance, s.expected_closing_balance, s.counted_cash, s.variance
 order by s.opened_at desc;
