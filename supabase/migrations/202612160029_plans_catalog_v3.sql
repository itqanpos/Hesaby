begin;
alter table public.subscription_plans
  add column if not exists code              text,
  add column if not exists vat_included      boolean not null default false,
  add column if not exists trial_days        integer,
  add column if not exists price_lock_months integer,
  add column if not exists limits_soft       boolean not null default true,
  add column if not exists price_note        text;
comment on column public.subscription_plans.code is
  'مفتاح ثابت للباقة لا يتغير بعد الإنشاء (shop_monthly، distributor_lifetime…). هو المرجع في أي ربط خارجي.';
comment on column public.subscription_plans.vat_included is
  'السعر المعلن شامل ضريبة القيمة المضافة. لا يُحسب أي ضريبة في الكود.';
comment on column public.subscription_plans.trial_days is
  'أيام التجربة المجانية على الباقة. NULL = بدون تجربة.';
comment on column public.subscription_plans.price_lock_months is
  'عدد الأشهر التي يثبت فيها السعر للعميل بعد الاشتراك.';
comment on column public.subscription_plans.limits_soft is
  'true = تجاوز الحد تنبيه وليس منع بيع/استخدام.';
do $$
declare
  v_dups text;
begin
  select string_agg(name || ' (×' || cnt::text || ')', '، ')
    into v_dups
    from (select name, count(*) as cnt
            from public.subscription_plans
           group by name
          having count(*) > 1) d;
  if v_dups is not null then
    raise exception 'أسماء باقات مكررة، مش ممكن نبني code منها: %', v_dups
      using errcode = '23505';
  end if;
end;
$$;
update public.subscription_plans set code = name where code is null;
do $$
begin
  if exists (select 1 from public.subscription_plans where code is null) then
    raise exception 'plan without code after backfill';
  end if;
end;
$$;
alter table public.subscription_plans alter column code set not null;
create unique index if not exists subscription_plans_code_key
  on public.subscription_plans (code);
create or replace view public.plans
with (security_invoker = true) as
select p.code,
       p.id                as plan_row_id,
       p.label,
       p.package_key,
       p.billing_cycle,
       p.price,
       p.vat_included,
       p.trial_days,
       p.price_lock_months,
       p.limits_soft,
       p.price_note,
       p.tier,
       p.duration_days,
       p.max_users,
       p.max_branches,
       p.max_reps,
       p.max_devices,
       p.max_products,
       p.max_invoices_month,
       p.storage_mb,
       p.features,
       p.is_active,
       p.sort_order
  from public.subscription_plans p;
comment on view public.plans is
  'كتالوج الباقات بمفتاح code. عرض فوق subscription_plans (نفس الصفوف) — لا نسخة ثانية من البيانات.';
grant select on public.plans to authenticated;
do $$
begin
  if exists (select 1 from pg_constraint where conname = 'companies_plan_id_valid') then
    alter table public.companies drop constraint companies_plan_id_valid;
  end if;
  alter table public.companies
    add constraint companies_plan_id_valid
    check (plan_id is null or plan_id = any (array['basic','pro','shop','merchant','distributor','chains','lifetime']));
end;
$$;
alter table public.companies
  add column if not exists max_devices integer;
comment on column public.companies.max_devices is
  'نسخة حد الأجهزة من الباقة وقت الإسناد/التجديد. NULL = بلا حد.';
create or replace function public.admin_company_assign_plan(
  p_company_id  uuid,
  p_plan_row_id uuid,
  p_reason      text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_plan    public.subscription_plans;
  v_before  jsonb;
  v_after   jsonb;
begin
  perform public.require_admin_permission('subscriptions.write');
  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  select * into v_plan from public.subscription_plans where id = p_plan_row_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  if not v_plan.is_active then
    raise exception 'plan_inactive' using errcode = '22023';
  end if;
  select jsonb_build_object(
           'plan_id', plan_id,
           'max_users', max_users,
           'max_branches', max_branches,
           'max_products', max_products,
           'max_invoices_month', max_invoices_month,
           'max_reps', max_reps,
           'max_devices', max_devices,
           'name', name)
    into v_before
    from public.companies where id = p_company_id;
  if v_before is null then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;
  update public.companies
     set plan_id            = v_plan.tier,
         max_users          = v_plan.max_users,
         max_branches       = v_plan.max_branches,
         max_products       = v_plan.max_products,
         max_invoices_month = v_plan.max_invoices_month,
         max_reps           = v_plan.max_reps,
         max_devices        = v_plan.max_devices,
         updated_at         = now()
   where id = p_company_id
  returning jsonb_build_object(
              'plan_id', plan_id,
              'max_users', max_users,
              'max_branches', max_branches,
              'max_products', max_products,
              'max_invoices_month', max_invoices_month,
              'max_reps', max_reps,
              'max_devices', max_devices,
              'name', name)
    into v_after;
  perform public.admin_audit(
    p_action       => 'company.plan_assigned',
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_after->>'name',
    p_reason       => btrim(p_reason),
    p_before       => v_before,
    p_after        => v_after,
    p_metadata     => jsonb_build_object(
      'plan_row_id', v_plan.id,
      'plan_label', v_plan.label,
      'plan_tier', v_plan.tier,
      'plan_price', v_plan.price,
      'plan_duration_days', v_plan.duration_days,
      'snapshot', true
    )
  );
  return jsonb_build_object(
    'ok', true,
    'plan_name', v_plan.name,
    'plan_label', v_plan.label,
    'limits', v_after
  );
end;
$function$;
revoke all on function public.admin_company_assign_plan(uuid, uuid, text) from public;
revoke all on function public.admin_company_assign_plan(uuid, uuid, text) from anon;
grant execute on function public.admin_company_assign_plan(uuid, uuid, text) to authenticated;
create or replace function public.admin_payment_apply(
  p_payment_id uuid,
  p_reason     text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_pay      public.subscription_payments;
  v_plan     public.subscription_plans;
  v_company  public.companies;
  v_before   jsonb;
  v_after    jsonb;
  v_until    timestamptz;
  v_lifetime boolean;
begin
  perform public.require_admin_permission('subscriptions.write');
  select * into v_pay from public.subscription_payments where id = p_payment_id;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.applied_at is not null then
    raise exception 'payment_already_applied' using errcode = '22023';
  end if;
  if v_pay.status <> 'received' then
    raise exception 'payment_not_received' using errcode = '22023';
  end if;
  if v_pay.plan_id is null then
    raise exception 'payment_without_plan' using errcode = '22023';
  end if;
  select * into v_plan from public.subscription_plans where id = v_pay.plan_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  select * into v_company from public.companies where id = v_pay.company_id;
  if not found then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;
  v_lifetime := (v_plan.billing_cycle = 'lifetime' or v_plan.duration_days is null);
  v_until := case
               when v_lifetime then timestamptz '2100-01-30 00:00:00+00'
               when v_pay.period_end is not null then v_pay.period_end::timestamptz
               else coalesce(v_company.subscribed_until, now()) + v_plan.duration_days * interval '1 day'
             end;
  v_before := jsonb_build_object(
    'subscription_status', v_company.subscription_status,
    'plan_id', v_company.plan_id,
    'subscribed_until', v_company.subscribed_until,
    'billing_cycle', v_company.billing_cycle,
    'is_lifetime', v_company.is_lifetime,
    'max_users', v_company.max_users,
    'max_branches', v_company.max_branches,
    'max_products', v_company.max_products,
    'max_invoices_month', v_company.max_invoices_month,
    'max_reps', v_company.max_reps,
    'max_devices', v_company.max_devices
  );
  update public.companies
     set subscription_status     = 'active',
         plan_id                 = coalesce(v_plan.tier, plan_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = case when v_lifetime then billing_cycle else v_plan.billing_cycle end,
         is_lifetime             = v_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         max_users               = v_plan.max_users,
         max_branches            = v_plan.max_branches,
         max_products            = v_plan.max_products,
         max_invoices_month      = v_plan.max_invoices_month,
         max_reps                = v_plan.max_reps,
         max_devices             = v_plan.max_devices,
         updated_at              = now()
   where id = v_pay.company_id
  returning jsonb_build_object(
    'subscription_status', subscription_status,
    'plan_id', plan_id,
    'subscribed_until', subscribed_until,
    'billing_cycle', billing_cycle,
    'is_lifetime', is_lifetime,
    'max_users', max_users,
    'max_branches', max_branches,
    'max_products', max_products,
    'max_invoices_month', max_invoices_month,
    'max_reps', max_reps,
    'max_devices', max_devices
  ) into v_after;
  update public.subscription_payments
     set applied_at = now(),
         applied_by = auth.uid(),
         verified_by = coalesce(verified_by, auth.uid()),
         verified_at = coalesce(verified_at, now())
   where id = p_payment_id;
  perform public.admin_audit(
    'payment.apply', 'subscription_payment', p_payment_id,
    v_company.name || ' — ' || v_plan.label,
    p_reason, v_before, v_after,
    jsonb_build_object('plan', v_plan.name, 'amount', v_pay.amount, 'receipt_no', v_pay.receipt_no)
  );
  return jsonb_build_object(
    'payment_id', p_payment_id,
    'company_id', v_pay.company_id,
    'subscribed_until', v_until,
    'is_lifetime', v_lifetime,
    'before', v_before,
    'after', v_after
  );
end;
$function$;
revoke all on function public.admin_payment_apply(uuid, text) from public;
revoke all on function public.admin_payment_apply(uuid, text) from anon;
grant execute on function public.admin_payment_apply(uuid, text) to authenticated;
update public.subscription_plans
   set vat_included      = true,
       price_lock_months = 12,
       limits_soft       = true,
       updated_at        = now()
 where package_key in ('shop', 'merchant', 'distributor', 'chains');
update public.subscription_plans
   set trial_days = 14
 where package_key = 'distributor';
insert into public.subscription_plans (
  code, name, label, price, duration_days, billing_cycle, package_key, tier,
  max_users, max_branches, max_reps, max_devices, max_products, max_invoices_month,
  storage_mb, features, is_active, sort_order, vat_included, trial_days,
  price_lock_months, limits_soft, price_note
) values
  ('chains_monthly', 'chains_monthly', 'السلاسل — شهري', 2999, 30, 'monthly', 'chains', 'pro',
   100, 50, null, null, null, null, null,
   jsonb_build_object('package','chains','price_from',true,'trial_days',14,
                      'addon_branch',249,'addon_user',99,'addon_rep',129,
                      'setup_fee_min',1000,'setup_fee_max',1500,'prices_include_vat',true),
   true, 40, true, 14, 12, true, 'سعر مخصص لكل عميل — يبدأ من 2,999'),
  ('chains_yearly', 'chains_yearly', 'السلاسل — سنوي', 29990, 365, 'yearly', 'chains', 'pro',
   100, 50, null, null, null, null, null,
   jsonb_build_object('package','chains','price_from',true,'trial_days',14,
                      'addon_branch',249,'addon_user',99,'addon_rep',129,
                      'setup_fee_min',1000,'setup_fee_max',1500,'prices_include_vat',true),
   true, 41, true, 14, 12, true, '١٠ شهور بسعر — يبدأ من 29,990'),
  ('chains_lifetime', 'chains_lifetime', 'السلاسل — مدى الحياة', 119990, null, 'lifetime', 'chains', 'pro',
   100, 50, null, null, null, null, null,
   jsonb_build_object('package','chains','price_from',true,'lifetime',true,
                      'lifetime_includes',jsonb_build_array('hosting','updates','support'),
                      'prices_include_vat',true),
   true, 42, true, null, null, true, 'سعر مخصص لكل عميل — يبدأ من 119,990'),
  ('shop_lifetime', 'shop_lifetime', 'المحل — مدى الحياة', 11990, null, 'lifetime', 'shop', 'basic',
   2, 1, 0, null, null, 2000, null,
   jsonb_build_object('package','shop','lifetime',true,
                      'lifetime_includes',jsonb_build_array('hosting','updates','support'),
                      'lifetime_years_charged',4,'prices_include_vat',true),
   true, 12, true, null, null, true, 'دفعة واحدة = ٤ سنين بسعر — بدون تجديد'),
  ('merchant_lifetime', 'merchant_lifetime', 'التاجر — مدى الحياة', 27990, null, 'lifetime', 'merchant', 'pro',
   5, 3, 3, null, null, 10000, null,
   jsonb_build_object('package','merchant','lifetime',true,
                      'lifetime_includes',jsonb_build_array('hosting','updates','support'),
                      'lifetime_years_charged',4,'prices_include_vat',true),
   true, 22, true, null, null, true, 'دفعة واحدة = ٤ سنين بسعر — بدون تجديد'),
  ('distributor_lifetime', 'distributor_lifetime', 'الموزع — مدى الحياة', 51990, null, 'lifetime', 'distributor', 'pro',
   15, 10, 15, null, null, 50000, null,
   jsonb_build_object('package','distributor','lifetime',true,
                      'lifetime_includes',jsonb_build_array('hosting','updates','support'),
                      'lifetime_years_charged',4,'prices_include_vat',true),
   true, 32, true, null, null, true, 'دفعة واحدة = ٤ سنين بسعر — بدون تجديد')
on conflict (code) do update
  set label             = excluded.label,
      price             = excluded.price,
      duration_days     = excluded.duration_days,
      billing_cycle     = excluded.billing_cycle,
      package_key       = excluded.package_key,
      tier              = excluded.tier,
      max_users         = excluded.max_users,
      max_branches      = excluded.max_branches,
      max_reps          = excluded.max_reps,
      max_devices       = excluded.max_devices,
      max_products      = excluded.max_products,
      max_invoices_month = excluded.max_invoices_month,
      features          = excluded.features,
      is_active         = excluded.is_active,
      sort_order        = excluded.sort_order,
      vat_included      = excluded.vat_included,
      trial_days        = excluded.trial_days,
      price_lock_months = excluded.price_lock_months,
      limits_soft       = excluded.limits_soft,
      price_note        = excluded.price_note,
      updated_at        = now();
do $$
declare
  v_missing text;
begin
  select string_agg(x, '، ') into v_missing
    from unnest(array['shop_monthly','shop_yearly','shop_lifetime',
                      'merchant_monthly','merchant_yearly','merchant_lifetime',
                      'distributor_monthly','distributor_yearly','distributor_lifetime',
                      'chains_monthly','chains_yearly','chains_lifetime']) x
   where not exists (select 1 from public.subscription_plans p where p.code = x);
  if v_missing is not null then
    raise exception 'missing plan codes: %', v_missing;
  end if;
  if exists (select 1 from public.subscription_plans where vat_included is not true
              and package_key in ('shop','merchant','distributor','chains')) then
    raise exception 'vat_included not set on active packages';
  end if;
  if not has_function_privilege('authenticated', 'public.admin_payment_apply(uuid,text)', 'execute') then
    raise exception 'admin_payment_apply not granted';
  end if;
end;
$$;
notify pgrst, 'reload schema';
commit;
