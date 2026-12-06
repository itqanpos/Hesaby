-- Read-only checks after 202612060007. Nothing here writes.

-- 1) Does the installed function still assign plan_id, or still read
--    subscription_plans? Both must be false.
select p.oid::regprocedure::text                                as signature,
       pg_get_functiondef(p.oid) ~* 'plan_id\s*=\s*p_plan_id'   as writes_plan_id,
       pg_get_functiondef(p.oid) ilike '%subscription_plans%'    as reads_plans_table
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname = 'admin_renew_subscription';

-- 2) Every CHECK constraint on companies, to compare with what the function
--    writes (plan_id: basic/pro/null, billing_cycle: monthly/yearly/null).
select conname, pg_get_constraintdef(oid) as definition
  from pg_constraint
 where conrelid = 'public.companies'::regclass
   and contype = 'c'
 order by conname;

-- 3) Payments recorded so far: a successful renewal adds one row.
select id, company_id, amount, payment_method, notes, created_at
  from public.subscription_payments
 order by created_at desc
 limit 10;

-- 4) Where the test company stands now.
select id, name, subscription_status, plan_id, billing_cycle,
       subscribed_until, subscription_end, is_lifetime, is_active
  from public.companies
 order by created_at desc;
