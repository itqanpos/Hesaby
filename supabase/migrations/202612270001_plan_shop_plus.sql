begin;

insert into public.subscription_plans (
  code, name, label, price, duration_days, billing_cycle, package_key, tier,
  max_users, max_branches, max_reps, max_devices, max_products, max_invoices_month,
  storage_mb, features, is_active, sort_order, vat_included, trial_days,
  price_lock_months, limits_soft, price_note
) values
  ('shop_plus_monthly', 'shop_plus_monthly', 'المحل بلس — شهري', 499, 30, 'monthly', 'shop_plus', 'basic',
   3, 1, 2, 5, null, 6000,
   null,
   jsonb_build_object('package','shop_plus','addon_branch',249,'addon_user',99,'addon_rep',129,
                      'setup_fee_min',1000,'setup_fee_max',1500,'prices_include_vat',true),
   true, 15, true, null, 12, true, null),
  ('shop_plus_yearly', 'shop_plus_yearly', 'المحل بلس — سنوي', 4990, 365, 'yearly', 'shop_plus', 'basic',
   3, 1, 2, 5, null, 6000,
   null,
   jsonb_build_object('package','shop_plus','addon_branch',249,'addon_user',99,'addon_rep',129,
                      'setup_fee_min',1000,'setup_fee_max',1500,'prices_include_vat',true),
   true, 16, true, null, 12, true, '١٠ شهور بسعر'),
  ('shop_plus_lifetime', 'shop_plus_lifetime', 'المحل بلس — مدى الحياة', 19990, null, 'lifetime', 'shop_plus', 'basic',
   3, 1, 2, 5, null, 6000,
   null,
   jsonb_build_object('package','shop_plus','lifetime',true,
                      'lifetime_includes',jsonb_build_array('hosting','updates','support'),
                      'lifetime_years_charged',4,'prices_include_vat',true),
   true, 17, true, null, null, true, 'دفعة واحدة = ٤ سنين بسعر — بدون تجديد')
on conflict (code) do update
  set label              = excluded.label,
      price              = excluded.price,
      duration_days      = excluded.duration_days,
      billing_cycle      = excluded.billing_cycle,
      package_key        = excluded.package_key,
      tier               = excluded.tier,
      max_users          = excluded.max_users,
      max_branches       = excluded.max_branches,
      max_reps           = excluded.max_reps,
      max_devices        = excluded.max_devices,
      max_products       = excluded.max_products,
      max_invoices_month = excluded.max_invoices_month,
      features           = excluded.features,
      is_active          = excluded.is_active,
      sort_order         = excluded.sort_order,
      vat_included       = excluded.vat_included,
      trial_days         = excluded.trial_days,
      price_lock_months  = excluded.price_lock_months,
      limits_soft        = excluded.limits_soft,
      price_note         = excluded.price_note,
      updated_at         = now();

alter table public.companies drop constraint if exists companies_plan_id_valid;
alter table public.companies
  add constraint companies_plan_id_valid
  check (
    plan_id is null
    or plan_id = any (array[
         'basic', 'pro', 'shop', 'merchant', 'distributor', 'chains', 'lifetime',
         'shop_monthly', 'shop_yearly', 'shop_lifetime',
         'shop_plus_monthly', 'shop_plus_yearly', 'shop_plus_lifetime',
         'merchant_monthly', 'merchant_yearly', 'merchant_lifetime',
         'distributor_monthly', 'distributor_yearly', 'distributor_lifetime',
         'chains_monthly', 'chains_yearly', 'chains_lifetime',
         'qa_payments_monthly'
       ])
  );

do $verify$
declare
  v_count integer;
begin
  select count(*) into v_count
    from public.subscription_plans
   where code in ('shop_plus_monthly','shop_plus_yearly','shop_plus_lifetime')
     and is_active
     and package_key = 'shop_plus'
     and max_users = 3 and max_branches = 1 and max_reps = 2
     and max_invoices_month = 6000;
  if v_count <> 3 then
    raise exception 'verify: المحل بلس مش مكتمل (% من 3)', v_count;
  end if;

  if not exists (
    select 1 from pg_constraint
     where conname = 'companies_plan_id_valid'
       and pg_get_constraintdef(oid) like '%shop_plus_monthly%'
  ) then
    raise exception 'verify: companies_plan_id_valid مش بيقبل أكواد المحل بلس';
  end if;

  if exists (
    select 1 from public.subscription_plans
     where code in ('shop_monthly','merchant_monthly','distributor_monthly')
       and not is_active
  ) then
    raise exception 'verify: باقة أساسية اتأثرت';
  end if;
end
$verify$;

notify pgrst, 'reload schema';
commit;
