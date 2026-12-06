-- Atomic admin renewal: payment row + company subscription in one transaction.
--
-- Before: the Flutter dialog inserted into subscription_payments, then updated
-- companies as a second request. A failure between the two charged the company
-- without extending the subscription, and the payments dialog showed a payment
-- for a company that stayed expired.
--
-- Now: one RPC. A plpgsql function body is a single transaction, so either both
-- rows land or neither does.
--
-- SECURITY DEFINER because the caller only has the platform-admin policies and
-- the function must write two tables; the body gates on public.is_platform_admin()
-- before touching anything, so a non-admin caller gets 42501 and no rows change.
--
-- Column list matches what the client wrote before this migration:
--   subscription_payments(company_id, plan_id, amount, expiry_date, created_by)
--   companies(plan_id, subscription_start, subscription_end, subscription_status,
--             is_active, suspension_reason)
-- The client keeps a two-write fallback until this function exists in the
-- database (see AdminCompaniesDirectoryRepository.renewSubscription).

create or replace function public.admin_renew_subscription(
  p_company_id uuid,
  p_plan_id    uuid,
  p_plan_name  text,
  p_amount     numeric,
  p_expiry_date timestamptz
)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  if not public.is_platform_admin() then
    raise exception 'Only a platform admin can renew a subscription'
      using errcode = '42501';
  end if;

  if not exists (select 1 from public.companies c where c.id = p_company_id) then
    raise exception 'Company % does not exist', p_company_id
      using errcode = '23503';
  end if;

  insert into public.subscription_payments (
    company_id,
    plan_id,
    amount,
    expiry_date,
    created_by
  ) values (
    p_company_id,
    p_plan_id,
    p_amount,
    p_expiry_date,
    auth.uid()
  );

  update public.companies
     set plan_id             = p_plan_id,
         subscription_start  = now(),
         subscription_end    = p_expiry_date,
         subscription_status = p_plan_name,
         is_active           = true,
         suspension_reason   = null
   where id = p_company_id;
end;
$$;

comment on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) is
  'Records the payment and extends the company subscription in one transaction. Platform admins only.';

revoke all on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) from public;
grant execute on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) to authenticated;
