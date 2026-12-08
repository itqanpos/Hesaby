-- ============================================================================
-- Check : 202612080007_shift_per_person.sql
-- Read-only. Run before the migration of the same version.
-- ============================================================================

-- 1) What the shifts table has today.
select column_name, data_type, is_nullable, column_default
  from information_schema.columns
 where table_schema = 'public' and table_name = 'shifts'
 order by ordinal_position;

-- 2) Open shifts per person. Anything with n > 1 must be closed before the
--    unique index can be created.
select company_id,
       coalesce(user_id::text, '(no user_id yet)') as who,
       count(*) as n,
       min(opened_at) as oldest,
       max(opened_at) as newest
  from public.shifts
 where status = 'open'
 group by company_id, coalesce(user_id::text, '(no user_id yet)')
 order by n desc, company_id;

-- 3) Can cashier_id be turned into a user id?
select exists (
         select 1 from information_schema.columns
          where table_schema = 'public' and table_name = 'members' and column_name = 'user_id'
       ) as members_has_user_id,
       exists (
         select 1 from information_schema.columns
          where table_schema = 'public' and table_name = 'shifts' and column_name = 'cashier_id'
       ) as shifts_has_cashier_id;

-- 4) Historical cash movements that carry no shift, by source (last 30 days).
select ct.source_type, ct.direction, count(*) as movements_without_shift
  from public.cash_transactions ct
  join public.cash_accounts a on a.id = ct.account_id
 where ct.shift_id is null
   and a.type = 'cash'
   and ct.transaction_date >= now() - interval '30 days'
 group by ct.source_type, ct.direction
 order by movements_without_shift desc;

-- 5) Is the guard already installed?
select exists (
  select 1 from pg_trigger
   where tgname = 'trg_cash_transactions_require_open_shift' and not tgisinternal
) as guard_trigger_installed;
