-- Fix admin_renew_subscription() so it writes the live schema.
--
-- 202612060005 created this function against a schema the project does not
-- have: it inserted subscription_payments(plan_id, expiry_date) and updated
-- companies(subscription_start, subscription_end). The live project carries
-- neither pair of columns, so every renewal died with
--   Could not find the 'expiry_date' column of 'subscription_payments'
-- and nothing was written: no payment row, no extension.
--
-- Live columns this function may touch (confirmed from the Supabase project):
--   subscription_payments(id, company_id, amount, payment_method, notes,
--                         created_by, created_at)
--   companies(... plan_id text, subscription_status, trial_ends_at,
--              subscription_started_at, subscribed_until, is_lifetime,
--              subscription_start, subscription_end, billing_cycle,
--              is_active, is_suspended, suspension_reason, updated_at ...)
--
-- The signature is deliberately unchanged (uuid, uuid, text, numeric,
-- timestamptz) and keeps the same parameter names, because the shipped
-- client calls this function by name over PostgREST. The body is what was
-- wrong, not the contract, so the function is dropped and recreated with the
-- same signature instead of adding an overload the old build cannot use.
--
-- Single source of truth for "when does this company stop working" is
-- `subscribed_until` (trial companies: `trial_ends_at`). That is what the app
-- reads: CompanySubscription.daysRemaining, the "تاريخ الانتهاء" line in
-- حسابي, the "نشط · N يوم" badge, and the date the renewal dialog extends
-- from. `subscription_end` is written here only to keep the two columns from
-- disagreeing; nothing in the app reads it any more.
--
-- A lifetime licence (a plan with no duration_days, so the client sends no
-- expiry date) is stored the way the platform already stores it: is_lifetime
-- = true and subscribed_until parked at 2100-01-30. The app renders any
-- subscribed_until in the year 2100 as "مدى الحياة" and never as a day count
-- (the "26718 يوم" figure the admin list showed was exactly that date).
--
-- `companies.plan_id` is free text. The actions dialog lets the operator type
-- a tier ('basic' | 'pro'); this renewal writes the subscription_plans row id
-- as text, which the app's tier parser does not recognise, so the UI labels
-- the plan from `billing_cycle` instead of `plan_id` (see
-- CompanySubscription.planLabel). `billing_cycle` is therefore always set.
--
-- Suspension is a separate operator decision with a reason attached
-- (admin_suspend_company), so a renewal extends the paid period without
-- silently lifting it.

drop function if exists public.admin_renew_subscription(
  uuid, uuid, text, numeric, timestamptz
);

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
  v_plan        jsonb;
  v_days        int;
  v_cycle       text;
  v_is_lifetime boolean;
  v_until       timestamptz;
  v_label       text;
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

  -- Read the plan row through to_jsonb so a column this project turns out not
  -- to have can never break a renewal: a missing key simply reads as null.
  select to_jsonb(sp) into v_plan
    from public.subscription_plans sp
   where sp.id = p_plan_id;

  v_days := case
              when v_plan ? 'duration_days' then (v_plan ->> 'duration_days')::int
            end;
  v_label := coalesce(nullif(trim(p_plan_name), ''), v_plan ->> 'label');

  v_is_lifetime := p_expiry_date is null;
  v_until := case
               when v_is_lifetime then timestamptz '2100-01-30 00:00:00+00'
               else p_expiry_date
             end;
  v_cycle := case
               when v_is_lifetime then 'lifetime'
               when v_days is not null and v_days >= 365 then 'yearly'
               when v_days is not null then 'monthly'
             end;

  update public.companies
     set subscription_status     = 'active',
         plan_id                 = p_plan_id::text,
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = coalesce(v_cycle, billing_cycle),
         is_lifetime             = v_is_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         updated_at              = now()
   where id = p_company_id;

  -- subscription_payments has no plan and no expiry column, so the note is
  -- the only place the revenue report can learn what was sold and until when.
  v_notes := 'تجديد — ' || coalesce(v_label, 'باقة') || ' — '
             || case
                  when v_is_lifetime then 'مدى الحياة'
                  else 'ينتهي ' || to_char(v_until, 'YYYY-MM-DD')
                end;

  insert into public.subscription_payments (
    company_id,
    amount,
    payment_method,
    notes,
    created_by
  ) values (
    p_company_id,
    p_amount,
    'cash',
    v_notes,
    auth.uid()
  );
end;
$$;

comment on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) is
  'Records the payment and extends companies.subscribed_until in one transaction. Platform admins only.';

revoke all on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) from public;
grant execute on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) to authenticated;
