-- admin_renew_subscription(): let the renewal set companies.plan_id.
--
-- The admin screens show the tier (الأساسية / برو) next to a company's status,
-- and every renewal so far left `plan_id` untouched, so a company renewed from
-- the directory kept whatever tier it had - usually none.
--
-- The tier cannot be derived from the plan: `subscription_plans` carries a
-- label, a price and a duration, no level. It is a commercial decision, so the
-- operator picks it in the renewal dialog and it arrives as p_tier.
--
-- p_tier is validated against the live CHECK (`companies_plan_id_valid`
-- allows only NULL, 'basic', 'pro'). A bad value raises 22023 instead of
-- reaching the UPDATE, so a typo shows the admin a clear message and nothing
-- is written. NULL means "leave plan_id as it is".
--
-- Signature note: the parameter is added with a DEFAULT, and the 5-argument
-- version is dropped in the same statement pair. Keeping both would make a
-- 5-argument call ambiguous ("function is not unique"), which would break the
-- build that is deployed right now. With the old one gone, a call that sends
-- only the first five parameters resolves to this function and p_tier stays
-- null: the shipped client keeps working, unchanged.

drop function if exists public.admin_renew_subscription(
  uuid, uuid, text, numeric, timestamptz
);

create or replace function public.admin_renew_subscription(
  p_company_id   uuid,
  p_plan_id      uuid,
  p_plan_name    text,
  p_amount       numeric,
  p_expiry_date  timestamptz,
  p_tier         text default null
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

  -- Never let an unexpected value reach companies.plan_id: the CHECK would
  -- reject it with a constraint error the admin cannot act on.
  if p_tier is not null and p_tier not in ('basic', 'pro') then
    raise exception 'Unsupported plan tier: % (allowed: basic, pro, or null)',
      p_tier
      using errcode = '22023';
  end if;

  v_name := coalesce(nullif(trim(p_plan_name), ''), 'باقة');

  -- No end date means a lifetime licence: that is how the client asks for one.
  v_is_lifetime := p_expiry_date is null;
  v_until := case
               when v_is_lifetime then timestamptz '2100-01-30 00:00:00+00'
               else p_expiry_date
             end;

  -- 'lifetime' is not an allowed billing_cycle value, so it stays null and the
  -- existing value is kept (coalesce below).
  v_cycle := case
               when v_is_lifetime then null
               when v_name ilike '%سنو%' or v_name ilike '%سنه%'
                 or v_name ilike '%year%' then 'yearly'
               when v_name ilike '%شهر%' or v_name ilike '%month%' then 'monthly'
               when v_until - now() >= interval '300 days' then 'yearly'
               else 'monthly'
             end;

  update public.companies
     set subscription_status     = 'active',
         plan_id                 = coalesce(p_tier, plan_id),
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
                end
             || case
                  when p_tier is null then ''
                  else ' — المستوى: ' || case p_tier
                                           when 'basic' then 'الأساسية'
                                           else 'برو'
                                         end
                end;

  insert into public.subscription_payments (
    company_id, amount, payment_method, notes, created_by
  ) values (
    p_company_id, p_amount, 'cash', v_notes, auth.uid()
  );
end;
$$;

comment on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz, text) is
  'Records the payment, extends companies.subscribed_until and optionally sets companies.plan_id, in one transaction. Platform admins only.';

revoke all on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz, text) from public;
grant execute on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz, text) to authenticated;

-- PostgREST caches the function list; without this a call can answer
-- PGRST202 ("could not find the function") until the next reload.
notify pgrst, 'reload schema';
