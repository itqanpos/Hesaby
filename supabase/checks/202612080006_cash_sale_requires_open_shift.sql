-- ============================================================================
-- Check : 202612080006_cash_sale_requires_open_shift.sql
-- Read-only. Run before the migration of the same version.
-- ============================================================================

-- 1) Is the guard already installed?
select
  exists (
    select 1 from pg_trigger
     where tgname = 'trg_cash_transactions_require_open_shift'
       and not tgisinternal
  ) as guard_trigger_installed,
  exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'cash_open_shift_id'
  ) as helper_installed;

-- 2) Which companies have a shift open right now, and how many.
select s.company_id,
       count(*) filter (where s.status = 'open') as open_shifts,
       max(s.opened_at) filter (where s.status = 'open') as latest_open_at
  from public.shifts s
 group by s.company_id
 order by open_shifts desc;

-- 3) Cash movements of the last 30 days that carry no shift, by source.
--    These are the rows that predate the rule. They are not touched.
select ct.source_type,
       ct.direction,
       count(*)                as movements_without_shift,
       min(ct.transaction_date) as oldest,
       max(ct.transaction_date) as newest
  from public.cash_transactions ct
  join public.cash_accounts a on a.id = ct.account_id
 where ct.shift_id is null
   and a.type = 'cash'
   and ct.transaction_date >= now() - interval '30 days'
 group by ct.source_type, ct.direction
 order by movements_without_shift desc;

-- 4) The cash accounts the guard looks at.
select company_id, id, name, type, is_active
  from public.cash_accounts
 where type = 'cash'
 order by company_id, name;
