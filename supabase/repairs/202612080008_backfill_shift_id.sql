-- ============================================================================
-- Repair : 202612080008_backfill_shift_id.sql
-- OPTIONAL. Run the migration 202612080008 first, then decide.
--
-- What it does: attaches cash movements that were written before the guard
-- worked (shift_id is NULL) to the shift the person had open at the moment of
-- the movement. Only movements from the last 2 days, only on a cash account,
-- and only when exactly ONE shift of that person contains the movement's
-- timestamp. Anything ambiguous is left alone.
--
-- Why it is safe:
--   * It writes one column, shift_id, on rows that have none. No amount, no
--     direction, no account, no date is touched, and nothing is deleted.
--   * A movement whose timestamp falls inside two shifts of the same person is
--     skipped, so the repair cannot guess.
--   * Movements whose recorder has no shift at all are skipped.
--   * It is idempotent: rows that already have a shift_id are never updated.
--   * To undo it: set shift_id = null on the same ids (they are printed by
--     section 2 before the update).
--
-- What it does NOT fix: the stored expected/variance of a shift that was
-- already closed while its movements were unattached. That number was written
-- at closing time. Section 4 recomputes it, but it rewrites a recorded figure,
-- so it is commented out and it is Mohamed's call.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) PREVIEW — read this before writing anything
-- ----------------------------------------------------------------------------
with matches as (
  select t.id                                  as movement_id,
         t.company_id,
         t.recorded_by,
         t.transaction_date,
         t.source_type,
         t.direction,
         t.amount,
         s.id                                  as shift_id,
         s.opened_at,
         s.closed_at,
         count(*) over (partition by t.id)     as shift_matches
    from public.cash_transactions t
    join public.cash_accounts a on a.id = t.account_id
    join public.shifts s
      on s.company_id = t.company_id
     and s.user_id    = t.recorded_by
     and t.transaction_date >= s.opened_at
     and t.transaction_date <= coalesce(s.closed_at, now())
   where t.shift_id is null
     and t.recorded_by is not null
     and lower(coalesce(a.type, 'cash')) not in ('card','credit_card','bank','instapay','wallet','cheque','check','other')
     and (to_jsonb(t) ->> 'reversal_of') is null
     and t.transaction_date >= now() - interval '2 days'
)
select movement_id, transaction_date, source_type, direction, amount,
       shift_id, opened_at, closed_at, shift_matches,
       case when shift_matches = 1 then 'will be attached' else 'skipped: ambiguous' end as result
  from matches
 order by transaction_date desc;

-- ----------------------------------------------------------------------------
-- 2) WRITE — attach the unambiguous ones
-- ----------------------------------------------------------------------------
begin;

with matches as (
  select t.id                                  as movement_id,
         t.company_id,
         t.recorded_by,
         t.transaction_date,
         s.id                                  as shift_id,
         count(*) over (partition by t.id)     as shift_matches
    from public.cash_transactions t
    join public.cash_accounts a on a.id = t.account_id
    join public.shifts s
      on s.company_id = t.company_id
     and s.user_id    = t.recorded_by
     and t.transaction_date >= s.opened_at
     and t.transaction_date <= coalesce(s.closed_at, now())
   where t.shift_id is null
     and t.recorded_by is not null
     and lower(coalesce(a.type, 'cash')) not in ('card','credit_card','bank','instapay','wallet','cheque','check','other')
     and (to_jsonb(t) ->> 'reversal_of') is null
     and t.transaction_date >= now() - interval '2 days'
),
picked as (
  select movement_id, (array_agg(shift_id))[1] as shift_id
    from matches
   where shift_matches = 1
   group by movement_id
)
update public.cash_transactions t
   set shift_id = p.shift_id
  from picked p
 where t.id = p.movement_id
   and t.shift_id is null
returning t.id, t.transaction_date, t.source_type, t.amount, t.shift_id;

commit;

-- ----------------------------------------------------------------------------
-- 3) VERIFY — expect zero for the window the repair covers
-- ----------------------------------------------------------------------------
select count(*) as still_unattached_today
  from public.cash_transactions
 where shift_id is null
   and transaction_date >= (now() at time zone 'Africa/Cairo')::date;

-- ----------------------------------------------------------------------------
-- 4) OPTIONAL — recompute expected/variance of shifts closed in the last day
--    from the movements now attached to them. Uncomment to run.
--    This rewrites expected_closing_balance and variance on closed shifts.
-- ----------------------------------------------------------------------------
-- begin;
-- update public.shifts s
--    set expected_closing_balance = coalesce(s.opening_float, s.opening_balance, 0) + m.movement,
--        variance                = coalesce(s.counted_cash, s.actual_closing_balance, 0)
--                                  - (coalesce(s.opening_float, s.opening_balance, 0) + m.movement)
--   from (
--     select s2.id,
--            coalesce(sum(case when t.direction = 'in' then t.amount else -t.amount end), 0) as movement
--       from public.shifts s2
--       left join public.cash_transactions t on t.shift_id = s2.id
--      where s2.status = 'closed'
--        and s2.closed_at >= now() - interval '1 day'
--      group by s2.id
--   ) m
--  where s.id = m.id;
-- commit;
