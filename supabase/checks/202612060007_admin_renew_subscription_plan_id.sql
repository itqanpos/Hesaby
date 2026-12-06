-- Read-only. Run after 202612060007.

-- 1) The function body must no longer assign plan_id (expect false).
select position('plan_id' in split_part(pg_get_functiondef(p.oid), 'update public.companies', 2)
                = 0 as dummy,
       pg_get_functiondef(p.oid) ilike '%plan_id                 =%' as still_writes_plan_id
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.proname = 'admin_renew_subscription';

-- 2) Every CHECK on companies, to compare with what the function writes.
select conname, pg_get_constraintdef(oid)
  from pg_constraint
 where conrelid = 'public.companies'::regclass and contype = 'c';

-- 3) Payments so far (a successful renewal adds one row).
select id, company_id, amount, payment_method, notes, created_at
  from public.subscription_payments order by created_at desc limit 10;
