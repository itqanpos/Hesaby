-- ============================================================================
-- Check queries : 202612060005_admin_renew_subscription.sql
-- Purpose       : Read-only. Run BEFORE and AFTER the migration and keep both
--                 outputs. Nothing here writes anything.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Is the function in the database yet?
-- ----------------------------------------------------------------------------
-- Empty result before the migration, one row after it.
-- ----------------------------------------------------------------------------
select
  p.proname                                as function_name,
  pg_get_function_identity_arguments(p.oid) as arguments,
  p.prosecdef                              as security_definer
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname = 'admin_renew_subscription';


-- ----------------------------------------------------------------------------
-- 2) Payments recorded without a matching renewal
-- ----------------------------------------------------------------------------
-- The failure the RPC removes: a payment row whose company was never extended.
-- Before the migration this list may already contain rows; after it, it should
-- stop growing.
-- ----------------------------------------------------------------------------
select
  sp.company_id,
  c.name                              as company_name,
  count(*)                            as payment_rows,
  max(sp.created_at)                  as last_payment_at,
  c.subscription_end,
  c.subscription_status
from public.subscription_payments sp
left join public.companies c on c.id = sp.company_id
where c.subscription_end is null
   or c.subscription_end < now()
group by sp.company_id, c.name, c.subscription_end, c.subscription_status
order by last_payment_at desc;


-- ----------------------------------------------------------------------------
-- 3) Companies with no subscription end date at all
-- ----------------------------------------------------------------------------
-- These are the rows the admin directory shows without an expiry line.
-- ----------------------------------------------------------------------------
select
  c.id,
  c.name,
  c.subscription_status,
  c.is_active,
  c.created_at
from public.companies c
where c.subscription_end is null
order by c.created_at desc;
