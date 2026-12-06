-- admin_renew_subscription(): stop writing a uuid into companies.plan_id.
--
-- Live failure after 006:
--   new row for relation "companies" violates check constraint
--   "companies_plan_id_valid"
-- companies.plan_id is checked against ('basic', 'pro')
-- (202610200001_company_subscriptions.sql), and 006 wrote p_plan_id::text, a
-- subscription_plans row id. The UPDATE failed, so the whole call rolled back
-- and no payment row was written.
--
-- A renewal now leaves plan_id untouched. The tier stays whatever the
-- operator set in the actions dialog; the plan that was sold is recorded in
-- the payment note.
--
-- companies_billing_cycle_valid allows ('monthly', 'yearly') in the repo
-- migration, so billing_cycle is only written for those two. A lifetime
-- licence is carried by is_lifetime + subscribed_until = 2100-01-30 and keeps
-- the existing billing_cycle.
--
-- Same signature and parameter names as 005/006: the shipped client keeps
-- working.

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
               when v_is_lifetime then null
               when v_days is not null and v_days >= 365 then 'yearly'
               when v_days is not null then 'monthly'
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

  v_notes := 'تجديد — ' || coalesce(v_label, 'باقة') || ' — '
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

revoke all on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) from public;
grant execute on function public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz) to authenticated;
