-- admin_renew_subscription(): stop writing a uuid into companies.plan_id.
--
-- Live failure after 006:
--   new row for relation "companies" violates check constraint
--   "companies_plan_id_valid"
-- The constraint (202610200001_company_subscriptions.sql, confirmed on the live
-- project) allows only NULL, 'basic' or 'pro'; 006 wrote p_plan_id::text, a
-- subscription_plans row id. The UPDATE failed, so the whole call rolled back
-- and no payment row was written.
--
-- `companies_billing_cycle_valid` allows only NULL, 'monthly' or 'yearly'
-- (also confirmed live), so a 'lifetime' value would have been the next
-- failure. A lifetime licence is now carried by is_lifetime plus
-- subscribed_until = 2100-01-30, and billing_cycle is left as it was.
--
-- This version also stops reading subscription_plans entirely. The function
-- used that table only to guess the billing cycle from the plan's duration, and
-- a missing or unreadable plan row would have failed a renewal that has all it
-- needs in its own arguments. The cycle is derived from the plan name the
-- client already sends, falling back to the length of the period being sold.
--
-- What a renewal writes on companies:
--   subscription_status = 'active'
--   subscribed_until    = the new end (or 2100-01-30 for a lifetime licence)
--   subscription_end    = same value, kept in step for older reports
--   billing_cycle       = 'monthly' | 'yearly', only when it can be told
--   is_lifetime         = true for a lifetime licence
--   subscription_started_at = unchanged if already set, else now()
--   is_active           = true
--   updated_at          = now()
-- It never touches plan_id, is_suspended or suspension_reason: the tier and a
-- suspension are separate operator decisions.
--
-- Same signature and parameter names as 005/006, so the deployed client keeps
-- working without a rebuild.

create or replace function public.admin_renew_subscription(
  p_company_id   uuid,
  p_plan_id      uuid,
  p_plan_name    text,
  p_amount       numeric,
  p_expiry_date  timestamptz
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_name        text;
  v_is_lifetime boolean;
  v_until       timestamptz;
  v_cycle       text;
  v_notes       text;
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

  if p_amount is null or p_amount < 0 then
    raise exception 'A renewal needs a non-negative amount'
      using errcode = '22023';
  end if;

  v_name := coalesce(nullif(trim(p_plan_name), ''), 'باقة');

  -- No end date means a lifetime licence: that is how the client asks for one.
  v_is_lifetime := p_expiry_date is null;
  v_until := case
               when v_is_lifetime then timestamptz '2100-01-30 00:00:00+00'
               else p_expiry_date
             end;

  -- 'lifetime' is not an allowed billing_cycle, so it stays null and the
  -- existing value is kept (coalesce below).
  v_cycle := case
               when v_is_lifetime then null
               when v_name ilike '%سنه%' or v_name ilike '%سنو%'
                 or v_name ilike '%سنوي%' or v_name ilike '%year%' then 'yearly'
               when v_name ilike '%شهر%' or v_name ilike '%month%' then 'monthly'
               when v_until - now() >= interval '300 days' then 'yearly'
               else 'monthly'
             end;

  update public.companies
     set subscription_status     = 'active',
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = coalesce(v_cycle, billing_cycle),
         is_lifetime             = v_is_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         updated_at              = now()
   where id = p_company_id;

  -- subscription_payments has no plan and no expiry column, so the note is the
  -- only place the revenue report can learn what was sold and until when.
  v_notes := 'تجديد — ' || v_name || ' — '
             || case
                  when v_is_lifetime then 'مدى الحياة'
                  else 'ينتهي ' || to_char(v_until, 'YYYY-MM-DD')
                end;

  insert into public.subscription_payments (
    company_id, amount, payment_method, notes, created_by
  ) values (
    p_company_id, p_amount, 'cash', v_notes, auth.uid()
  );
end;
$$;

comment on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) is
  'Records the payment and extends companies.subscribed_until in one transaction. Never writes plan_id. Platform admins only.';

revoke all on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) from public;
grant execute on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) to authenticated;
