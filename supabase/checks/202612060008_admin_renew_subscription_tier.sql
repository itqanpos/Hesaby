-- Read-only checks after 202612060008. Nothing here writes.

-- 1) Exactly one admin_renew_subscription, with p_tier last and defaulted.
select p.oid::regprocedure::text as signature,
       pg_get_function_arguments(p.oid) as arguments,
       pg_get_function_identity_arguments(p.oid) as identity_arguments
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname = 'admin_renew_subscription';

-- 2) The body must validate the tier and coalesce it into plan_id.
select pg_get_functiondef(p.oid) ilike '%Unsupported plan tier%'   as validates_tier,
       pg_get_functiondef(p.oid) ilike '%coalesce(p_tier, plan_id)%' as coalesces_plan_id
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname = 'admin_renew_subscription';

-- 3) No plan_id in the table is outside what the CHECK allows (expect 0).
select count(*) as invalid_plan_ids
  from public.companies
 where plan_id is not null and plan_id not in ('basic', 'pro');

-- 4) Where every company stands, tier included.
select name, subscription_status, plan_id, billing_cycle,
       subscribed_until, is_lifetime, is_active
  from public.companies
 order by created_at desc;
