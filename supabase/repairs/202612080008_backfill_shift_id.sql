-- ============================================================================
-- Repair : 202612080008_backfill_shift_id.sql
-- OPTIONAL, but needed on the live database: today's movements were stamped
-- with the wrong shifts by the hand-made trg_auto_assign_shift.
--
-- Run the migration 202612080008 first (it drops that trigger). Then:
--   section 1  preview, read it
--   section 2  re-link the unambiguous movements
--   section 3  verify
--   section 4  optional: close the old shifts nobody owns
--
-- Two classes of wrong movement are handled:
--   A) shift_id is NULL                       -> attach to the recorder's shift
--   B) shift_id points at a shift that is not -> re-attach to the recorder's
--      the recorder's own shift for that day     shift for that day
--
-- Only the last 2 days, only on a drawer account, and only when exactly ONE
-- shift of the recorder contains the movement's timestamp. Anything ambiguous
-- is listed and left alone. No amount, direction, account or date is touched.
-- Idempotent: a movement already on the right shift is never updated.
-- To undo: set shift_id back to NULL on the ids printed by the preview.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) PREVIEW — read this before writing anything
-- ----------------------------------------------------------------------------
with candidates as (
  select t.id                        as movement_id,
         t.company_id,
         t.recorded_by,
         t.transaction_date,
         t.source_type,
         t.direction,
         t.amount,
         t.shift_id                  as current_shift,
         s_cur.user_id               as current_shift_owner,
         coalesce(s_cur.business_date,
                  (s_cur.opened_at at time zone 'Africa/Cairo')::date) as current_shift_day,
         (t.transaction_date at time zone 'Africa/Cairo')::date       as movement_day
    from public.cash_transactions t
    join public.cash_accounts a on a.id = t.account_id
    left join public.shifts s_cur on s_cur.id = t.shift_id
   where t.recorded_by is not null
     and lower(coalesce(a.type, 'cash')) not in
         ('card', 'credit_card', 'bank', 'instapay', 'wallet', 'cheque', 'check', 'other')
     and (to_jsonb(t) ->> 'reversal_of') is null
     and t.transaction_date >= now() - interval '2 days'
     and (
           t.shift_id is null
           or s_cur.id is null
           or s_cur.user_id is distinct from t.recorded_by
           or coalesce(s_cur.business_date,
                       (s_cur.opened_at at time zone 'Africa/Cairo')::date)
              is distinct from (t.transaction_date at time zone 'Africa/Cairo')::date
         )
),
matches as (
  select c.*,
         s.id as candidate_shift,
         s.opened_at,
         s.closed_at,
         count(s.id) over (partition by c.movement_id) as shift_matches
    from candidates c
    left join public.shifts s
      on s.company_id = c.company_id
     and s.user_id    = c.recorded_by
     and c.transaction_date >= s.opened_at
     and c.transaction_date <= coalesce(s.closed_at, now())
)
select movement_id,
       transaction_date,
       source_type,
       direction,
       amount,
       current_shift,
       current_shift_owner,
       current_shift_day,
       candidate_shift,
       opened_at,
       shift_matches,
       case
         when shift_matches = 1 then 'will be attached to the shift above'
         when shift_matches = 0 then 'SKIPPED: the recorder had no shift at that moment'
         else 'SKIPPED: ' || shift_matches || ' shifts of the recorder contain that time'
       end as result
  from matches
 order by transaction_date desc;

-- ----------------------------------------------------------------------------
-- 2) WRITE — re-link the unambiguous ones
-- ----------------------------------------------------------------------------
begin;

with candidates as (
  select t.id as movement_id,
         t.company_id,
         t.recorded_by,
         t.transaction_date,
         t.shift_id as current_shift
    from public.cash_transactions t
    join public.cash_accounts a on a.id = t.account_id
    left join public.shifts s_cur on s_cur.id = t.shift_id
   where t.recorded_by is not null
     and lower(coalesce(a.type, 'cash')) not in
         ('card', 'credit_card', 'bank', 'instapay', 'wallet', 'cheque', 'check', 'other')
     and (to_jsonb(t) ->> 'reversal_of') is null
     and t.transaction_date >= now() - interval '2 days'
     and (
           t.shift_id is null
           or s_cur.id is null
           or s_cur.user_id is distinct from t.recorded_by
           or coalesce(s_cur.business_date,
                       (s_cur.opened_at at time zone 'Africa/Cairo')::date)
              is distinct from (t.transaction_date at time zone 'Africa/Cairo')::date
         )
),
picked as (
  select c.movement_id,
         (array_agg(s.id))[1] as shift_id
    from candidates c
    join public.shifts s
      on s.company_id = c.company_id
     and s.user_id    = c.recorded_by
     and c.transaction_date >= s.opened_at
     and c.transaction_date <= coalesce(s.closed_at, now())
   group by c.movement_id
  having count(*) = 1
)
update public.cash_transactions t
   set shift_id = p.shift_id
  from picked p
 where t.id = p.movement_id
   and t.shift_id is distinct from p.shift_id
returning t.id, t.transaction_date, t.source_type, t.direction, t.amount, t.shift_id;

commit;

-- ----------------------------------------------------------------------------
-- 3) VERIFY — both counts should be 0 for the last two days
-- ----------------------------------------------------------------------------
select count(*) filter (where t.shift_id is null)                as still_unattached,
       count(*) filter (where s.user_id is distinct from t.recorded_by) as still_owned_by_someone_else,
       count(*)                                                   as movements_in_window
  from public.cash_transactions t
  left join public.shifts s on s.id = t.shift_id
 where t.recorded_by is not null
   and t.transaction_date >= now() - interval '2 days';

-- ----------------------------------------------------------------------------
-- 4) OPTIONAL — close the old open shifts nobody owns
--    The three old open shifts (2 Nov, 2 Dec, 7 Dec) have user_id NULL, so
--    nobody can close them from the app and they would stay open forever.
--    This writes a closing state, not a rewrite: they were never closed.
--    It sets counted_cash = expected (variance 0) and says in the notes that
--    this was administrative, because nobody counted that drawer.
--
--    ORDER MATTERS: run section 2 first. Otherwise today's money, still
--    attached to those shifts, would be counted in their expected figure.
--    Uncomment to run.
-- ----------------------------------------------------------------------------
-- begin;
-- update public.shifts s
--    set status                  = 'closed',
--        closed_at               = now(),
--        opening_float           = coalesce(s.opening_float, s.opening_balance, 0),
--        expected_closing_balance = coalesce(s.opening_float, s.opening_balance, 0) + m.movement,
--        counted_cash            = coalesce(s.opening_float, s.opening_balance, 0) + m.movement,
--        actual_closing_balance  = coalesce(s.opening_float, s.opening_balance, 0) + m.movement,
--        variance                = 0,
--        notes                   = coalesce(s.notes || ' | ', '') ||
--                                  'إغلاق إداري: وردية قديمة بلا صاحب، لم يعدّها أحد'
--   from (
--     select s2.id,
--            coalesce(sum(case when t.direction = 'in' then t.amount else -t.amount end), 0) as movement
--       from public.shifts s2
--       left join public.cash_transactions t on t.shift_id = s2.id
--      where s2.status = 'open'
--        and s2.user_id is null
--        and coalesce(s2.business_date, (s2.opened_at at time zone 'Africa/Cairo')::date)
--            < (now() at time zone 'Africa/Cairo')::date
--      group by s2.id
--   ) m
--  where s.id = m.id;
-- commit;
