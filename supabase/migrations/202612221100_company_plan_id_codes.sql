-- 202612221100_company_plan_id_codes.sql
--
-- companies.plan_id كان بياخد نص المستوى ('basic'/'pro')، وcompany_plan_limit
-- بتدور على الباقة بـ(id::text = plan_id or name = plan_id or tier = plan_id).
-- النتيجة إن أي شركة على مستوى 'pro' بتاخد أول باقة في المستوى حسب sort_order
-- (merchant_monthly = 8 أجهزة)، يعني «السلاسل» و«الموزع» بياخدوا رقم التاجر.
--
-- الميجريشن ده بيحوّل plan_id لكود الباقة الحقيقي من جدول الباقات
-- (زي merchant_yearly) — كود فريد (subscription_plans_code_key) ومقروء،
-- وcompany_plan_limit بتلاقيه من `s.name = c.plan_id` من غير أي تعديل عليها.
--
-- التوافق الخلفي: النصوص القديمة (basic/pro/shop/merchant/distributor/chains/
-- lifetime) لسه مسموحة، عشان الشركات اللي مش في خريطة التحويل (شركه مصر على
-- 'pro') تفضل زي ما هي. لو اتضاف كود باقة جديد في subscription_plans لازم
-- يتضاف هنا كمان، لأن CHECK مش بيقدر يقرأ جدول.

begin;

-- 1) CHECK: النصوص القديمة + أكواد الباقات الحقيقية.
alter table public.companies drop constraint if exists companies_plan_id_valid;
alter table public.companies
  add constraint companies_plan_id_valid
  check (
    plan_id is null
    or plan_id = any (array[
         -- توافق خلفي: مستويات/باقات نصية قديمة
         'basic', 'pro', 'shop', 'merchant', 'distributor', 'chains', 'lifetime',
         -- أكواد الباقات من subscription_plans.code
         'shop_monthly', 'shop_yearly', 'shop_lifetime',
         'merchant_monthly', 'merchant_yearly', 'merchant_lifetime',
         'distributor_monthly', 'distributor_yearly', 'distributor_lifetime',
         'chains_monthly', 'chains_yearly', 'chains_lifetime',
         'qa_payments_monthly'
       ])
  );

comment on column public.companies.plan_id is
  'كود الباقة من subscription_plans.code (زي merchant_yearly). النصوص القديمة '
  '(basic/pro/…) لسه مقبولة للتوافق. company_plan_limit بتقراه عن طريق name.';

-- 2) التجديد: يكتب كود الباقة بدل المستوى.
--    التوقيع زي ما هو؛ p_tier بقى للوصف في ملاحظة الدفعة بس.
create or replace function public.admin_renew_subscription(
  p_company_id   uuid,
  p_plan_id      uuid,
  p_plan_name    text,
  p_amount       numeric,
  p_expiry_date  timestamp with time zone,
  p_tier         text default null
)
returns void
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_name        text;
  v_is_lifetime boolean;
  v_until       timestamptz;
  v_cycle       text;
  v_notes       text;
  v_plan_code   text;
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

  -- p_tier بقى وصف اختياري في ملاحظة الدفعة. لسه بنرفض قيمة مش موجودة في
  -- الكتالوج عشان الملاحظة ما تكتبش مستوى وهمي.
  if p_tier is not null
     and not exists (select 1 from public.subscription_plans s where s.tier = p_tier)
  then
    raise exception 'Unsupported plan tier: %', p_tier
      using errcode = '22023';
  end if;

  -- كود الباقة اللي اتجددت. لو الباقة مش معروفة (نداء قديم) نسيب اللي في الصف.
  select s.code into v_plan_code
    from public.subscription_plans s
   where s.id = p_plan_id;

  v_name := coalesce(nullif(trim(p_plan_name), ''), 'باقة');

  -- No end date means a lifetime licence: that is how the client asks for one.
  v_is_lifetime := p_expiry_date is null;
  v_until := case
               when v_is_lifetime then timestamptz '2100-01-30 00:00:00+00'
               else p_expiry_date
             end;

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
         plan_id                 = coalesce(v_plan_code, plan_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = coalesce(v_cycle, billing_cycle),
         is_lifetime             = v_is_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         updated_at              = now()
   where id = p_company_id;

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
    p_company_id, p_amount, 'manual', v_notes, auth.uid()
  );
end;
$function$;

-- 3) إسناد باقة من لوحة المنصة: يكتب الكود مش المستوى.
create or replace function public.admin_company_assign_plan(
  p_company_id  uuid,
  p_plan_row_id uuid,
  p_reason      text
)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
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
     set plan_id            = v_plan.code,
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
      'plan_code', v_plan.code,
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
    'plan_code', v_plan.code,
    'plan_label', v_plan.label,
    'limits', v_after
  );
end;
$function$;

-- 4) تطبيق الدفع/الاشتراك: يكتب كود الباقة بدل المستوى
--    (الجسم زي الحي بالحرف، الفرق الوحيد: v_plan.tier → v_plan.code)
CREATE OR REPLACE FUNCTION public.subscription_apply_core(p_payment_id uuid, p_source text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_pay      public.subscription_payments;
  v_plan     public.subscription_plans;
  v_company  public.companies;
  v_before   jsonb;
  v_after    jsonb;
  v_until    timestamptz;
  v_lifetime boolean;
  v_touched  uuid;
begin
  select * into v_pay
    from public.subscription_payments
   where id = p_payment_id
     for update;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.applied_at is not null then
    select c.subscribed_until into v_until
      from public.companies c where c.id = v_pay.company_id;
    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'payment_id', p_payment_id,
      'company_id', v_pay.company_id,
      'subscribed_until', v_until
    );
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
               else greatest(coalesce(v_company.subscribed_until, now()), now())
                    + (v_plan.duration_days * interval '1 day')
             end;
  v_before := jsonb_build_object(
    'subscription_status', v_company.subscription_status,
    'plan_id',             v_company.plan_id,
    'subscribed_until',    v_company.subscribed_until,
    'billing_cycle',       v_company.billing_cycle,
    'is_lifetime',         v_company.is_lifetime,
    'max_users',           v_company.max_users,
    'max_branches',        v_company.max_branches,
    'max_products',        v_company.max_products,
    'max_invoices_month',  v_company.max_invoices_month,
    'max_reps',            v_company.max_reps,
    'max_devices',         v_company.max_devices
  );
  update public.companies
     set subscription_status     = 'active',
         plan_id                 = coalesce(v_plan.code, plan_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = case when v_lifetime then billing_cycle
                                        else v_plan.billing_cycle end,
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
              'plan_id',             plan_id,
              'subscribed_until',    subscribed_until,
              'billing_cycle',       billing_cycle,
              'is_lifetime',         is_lifetime,
              'max_users',           max_users,
              'max_branches',        max_branches,
              'max_products',        max_products,
              'max_invoices_month',  max_invoices_month,
              'max_reps',            max_reps,
              'max_devices',         max_devices
            ) into v_after;
  update public.subscription_payments
     set applied_at  = now(),
         applied_by  = coalesce(auth.uid(), applied_by),
         verified_by = coalesce(verified_by, auth.uid()),
         verified_at = coalesce(verified_at, now())
   where id = p_payment_id
     and applied_at is null
  returning id into v_touched;
  if v_touched is null then
    return jsonb_build_object('ok', true, 'duplicate', true, 'payment_id', p_payment_id);
  end if;
  if p_source = 'admin' then
    perform public.admin_audit(
      'payment.apply', 'subscription_payment', p_payment_id,
      v_company.name || ' — ' || v_plan.label,
      p_reason, v_before, v_after,
      jsonb_build_object(
        'plan', v_plan.name,
        'plan_code', v_plan.code,
        'amount', v_pay.amount,
        'currency', v_pay.currency,
        'source', p_source
      )
    );
  end if;
  return jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'payment_id', p_payment_id,
    'company_id', v_pay.company_id,
    'subscribed_until', v_until,
    'is_lifetime', v_lifetime,
    'before', v_before,
    'after', v_after
  );
end;
$function$;

-- 5) خريطة الشركات الحالية (بالـid، مش بالاسم).
--    شركه مصر (96753fd7) مقصودة إنها ما تتلمسش: شركة مستخدم تاني.
update public.companies set plan_id = 'shop_monthly'
 where id in (
   'bf41a5e8-4837-4e86-89cd-3da104956b1d', -- شركه حمزة
   'd5be9003-ddb5-4d54-b340-36d6b97fb0d8', -- شركة محمود
   'a10e6fa5-27ba-409c-902f-11047c33936b', -- شركة بندر العمري
   'c1e86976-6aa6-4878-bc82-5dbae0633848'  -- QA TEST 922
 );

update public.companies set plan_id = 'distributor_yearly'
 where id in (
   'b81c68cb-a9e2-491f-85de-2c1ee9319758', -- شركة محمد
   'c8299bbf-8eb9-449e-9ddd-89641219b9c9'  -- سوبر ماركت الأمانة (ديمو)
 );

update public.companies set plan_id = 'merchant_monthly'
 where id = 'da2a1f54-0b64-468f-85b2-9897b5507c73'; -- QA Load Test - delete me

-- الديمو بيرجع لـ'pro' في hesaby_reset_demo؛ نخليه يكتب الكود الجديد.
do $$
declare
  v_oid oid;
  v_src text;
begin
  select p.oid, p.prosrc into v_oid, v_src from pg_proc p
   where p.proname = 'hesaby_reset_demo' limit 1;
  if v_oid is not null and position($q$plan_id               = 'pro'$q$ in v_src) > 0 then
    execute replace(
      pg_get_functiondef(v_oid),
      $q$plan_id               = 'pro'$q$,
      $q$plan_id               = 'distributor_yearly'$q$
    );
    select p.prosrc into v_src from pg_proc p where p.oid = v_oid;
    if position('distributor_yearly' in v_src) = 0 then
      raise exception 'hesaby_reset_demo: expected literal not found';
    end if;
  end if;
end;
$$;

commit;
