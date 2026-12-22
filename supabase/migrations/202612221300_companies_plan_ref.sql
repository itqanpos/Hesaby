-- ============================================================================
-- Migration : 202612221300_companies_plan_ref.sql
-- Purpose   : ربط الشركة بباقة محددة (plan_ref_id) بدل اسم المستوى.
--             الإصلاح في **مسار الكتابة** بس — مفيش backfill، والشركات
--             الموجودة كلها بتفضل زي ما هي بالظبط.
--
-- المشكلة اللي بيصلحها:
--   companies.plan_id بيخزن اسم المستوى (basic/pro/...)، مش الباقة.
--   و company_plan_limit بتحل الباقة بـ (s.tier = c.plan_id) وتاخد أول واحدة
--   حسب sort_order. المستوى pro فيه تلات باقات مختلفة: التاجر (8 أجهزة)،
--   الموزع (25)، السلاسل (بلا حد). فأي شركة بتتسند لها السلاسل أو الموزع
--   وسنابشوتها NULL بتاخد 8 من التاجر — وده اللي حصل مع شركة محمد.
--
-- اللي بيتغير (تلات دوال بس):
--   1) companies.plan_ref_id — عمود جديد (nullable، FK).
--   2) admin_company_assign_plan — بتكتب plan_ref_id = v_plan.id كمان.
--   3) subscription_apply_core — نفس الحاجة (وهي اللي admin_payment_apply
--      بينادي عليها، فمسار الدفع بيمشي من هنا).
--   4) admin_renew_subscription — بتكتب plan_ref_id من الباقة اللي اتجددت
--      (لو p_plan_id باقة حقيقية؛ لو مش موجودة، الربط القديم بيفضل زي ما هو).
--   5) company_plan_limit — plan_ref_id الأول، وبعدها نفس المنطق القديم
--      احتياطي، فشركة ماتربطتش سلوكها ما بيتغيرش ولا شعرة.
--
-- اللي مبيتغيرش:
--   * مفيش backfill ومفيش إسناد يدوي: الشركات الـ8 على الحي ماتلمستش.
--   * plan_id فاضل بيتكتب = tier (توافق مع أي كود بيقراه).
--   * الفلوس والدورة والاشتراك زي ما هما.
--
-- قبل الاستبدال، جسم الدالتين الحالي بيتحفظ في public.function_backups
-- (تعريف كامل + md5) عشان الرجوع يبقى حرفي لو احتجناه.
--
-- أجسام الدوال تحت منسوخة من الريبو: 202612160029 (assign_plan) و
-- 202612160030 (subscription_apply_core). لو الإنتاج اتغير بعدهم،
-- قارن تعريفه الحي (الاستعلام في آخر الملف) قبل التشغيل.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) صورة قبل
-- ---------------------------------------------------------------------------
create temp table _planref_before on commit drop as
  select (select count(*) from public.companies)          as companies,
         (select count(*) from public.company_devices)    as devices,
         (select count(*) from public.gl_journal_entries) as entries;

-- ---------------------------------------------------------------------------
-- 1) العمود
-- ---------------------------------------------------------------------------
alter table public.companies
  add column if not exists plan_ref_id uuid
  references public.subscription_plans (id) on delete restrict;

comment on column public.companies.plan_ref_id is
  'الباقة المحددة اللي منها بتتحسب الحدود. plan_id فاضل اسم المستوى للعرض والتوافق.';

create index if not exists companies_plan_ref_idx
  on public.companies (plan_ref_id);

-- ---------------------------------------------------------------------------
-- 2) نسخة احتياطية من تعريفات الدوال الحالية (رجوع حرفي لو احتاجنا)
-- ---------------------------------------------------------------------------
create table if not exists public.function_backups (
  id       uuid primary key default gen_random_uuid(),
  fn       text not null,
  def      text not null,
  def_md5  text not null,
  taken_at timestamptz not null default now()
);
comment on table public.function_backups is
  'نسخة من تعريف الدالة قبل استبدالها، عشان الرجوع يبقى حرفي.';
alter table public.function_backups enable row level security;
revoke all on table public.function_backups from public, anon, authenticated;

insert into public.function_backups (fn, def, def_md5)
select 'admin_company_assign_plan(uuid,uuid,text)',
       pg_get_functiondef('public.admin_company_assign_plan(uuid,uuid,text)'::regprocedure),
       md5(pg_get_functiondef('public.admin_company_assign_plan(uuid,uuid,text)'::regprocedure))
union all
select 'subscription_apply_core(uuid,text,text)',
       pg_get_functiondef('public.subscription_apply_core(uuid,text,text)'::regprocedure),
       md5(pg_get_functiondef('public.subscription_apply_core(uuid,text,text)'::regprocedure))
union all
select 'company_plan_limit(uuid,text)',
       pg_get_functiondef('public.company_plan_limit(uuid,text)'::regprocedure),
       md5(pg_get_functiondef('public.company_plan_limit(uuid,text)'::regprocedure))
union all
select 'admin_renew_subscription(uuid,uuid,text,numeric,timestamptz,text)',
       pg_get_functiondef('public.admin_renew_subscription(uuid,uuid,text,numeric,timestamptz,text)'::regprocedure),
       md5(pg_get_functiondef('public.admin_renew_subscription(uuid,uuid,text,numeric,timestamptz,text)'::regprocedure));

-- ---------------------------------------------------------------------------
-- 3) admin_company_assign_plan — بتكتب الباقة المحددة كمان
-- ---------------------------------------------------------------------------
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
         plan_ref_id        = v_plan.id,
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

-- ---------------------------------------------------------------------------
-- 4) subscription_apply_core — نفس الحاجة (مسار الدفع/التجديد)
-- ---------------------------------------------------------------------------
create or replace function public.subscription_apply_core(
  p_payment_id uuid,
  p_source     text,
  p_reason     text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $function$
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
         plan_id                 = coalesce(v_plan.tier, plan_id),
         plan_ref_id             = v_plan.id,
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
-- ---------------------------------------------------------------------------
-- 4ب) admin_renew_subscription — التجديد بيربط الباقة اللي اتجددت
--     (نفس جسم 202612060008 + سطر الربط. لو p_plan_id مش باقة موجودة،
--      الربط القديم بيفضل زي ما هو — مفيش تخمين.)
-- ---------------------------------------------------------------------------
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
         plan_ref_id             = coalesce(
                                      (select p.id from public.subscription_plans p
                                        where p.id = p_plan_id),
                                      plan_ref_id),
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

-- ---------------------------------------------------------------------------
-- 5) company_plan_limit — الباقة المربوطة الأول، والقديم احتياطي
-- ---------------------------------------------------------------------------
create or replace function public.company_plan_limit(p_company_id uuid, p_kind text)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
           -- 1) استثناء الشركة نفسها لو موجود
           case p_kind
             when 'users'    then c.max_users
             when 'branches' then c.max_branches
             when 'reps'     then c.max_reps
             when 'products' then c.max_products
             when 'devices'  then c.max_devices
           end,
           -- 2) الباقة المربوطة (plan_ref_id)
           case p_kind
             when 'users'    then linked.max_users
             when 'branches' then linked.max_branches
             when 'reps'     then linked.max_reps
             when 'products' then linked.max_products
             when 'devices'  then linked.max_devices
           end,
           -- 3) احتياطي للشركات اللي لسه ماتربطتش — نفس المنطق القديم بالحرف
           case p_kind
             when 'users'    then sp.max_users
             when 'branches' then sp.max_branches
             when 'reps'     then sp.max_reps
             when 'products' then sp.max_products
             when 'devices'  then sp.max_devices
           end
         )
    from public.companies c
    left join public.subscription_plans linked on linked.id = c.plan_ref_id
    left join lateral (
      select s.*
        from public.subscription_plans s
       where s.id::text = c.plan_id
          or s.name    = c.plan_id
          or s.tier    = c.plan_id
       order by (s.id::text = c.plan_id or s.name = c.plan_id) desc,
                s.is_active desc,
                s.sort_order asc
       limit 1
    ) sp on true
   where c.id = p_company_id;
$$;

-- ---------------------------------------------------------------------------
-- 6) التحقق
-- ---------------------------------------------------------------------------
do $$
declare
  v_def      text;
  v_fn       text;
  v_fns      text[] := array[
    'admin_company_assign_plan(uuid,uuid,text)',
    'subscription_apply_core(uuid,text,text)',
    'admin_renew_subscription(uuid,uuid,text,numeric,timestamptz,text)',
    'company_plan_limit(uuid,text)'
  ];
  v_unlinked int;
  v_devices  bigint;
  v_entries  bigint;
  v_cos      bigint;
begin
  -- 6.1 العمود
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'companies'
       and column_name = 'plan_ref_id'
  ) then
    raise exception 'companies.plan_ref_id لسه مش موجود';
  end if;

  -- 6.2 التلات دوال بتقرا/بتكتب plan_ref_id
  foreach v_fn in array v_fns loop
    v_def := pg_get_functiondef(('public.' || v_fn)::regprocedure);
    if position('plan_ref_id' in v_def) = 0 then
      raise exception '% لسه مش بيستخدم plan_ref_id', v_fn;
    end if;
    raise notice '% → md5 %', v_fn, md5(v_def);
  end loop;

  -- 6.2ب لو النسخة القديمة (5 معاملات) لسه موجودة، نبه — مش بنلمسها
  if to_regprocedure(
       'public.admin_renew_subscription(uuid,uuid,text,numeric,timestamptz)'
     ) is not null then
    raise notice 'تحذير: نسخة قديمة (5 معاملات) من admin_renew_subscription لسه موجودة. التطبيق بينادي الـ6 معاملات، فدي مش متغطية.';
  end if;

  -- 6.3 الشركات ما اتلمستش: نفس العدد، ونفس عدد اللي لسه من غير ربط
  select count(*) into v_cos      from public.companies;
  select count(*) into v_unlinked from public.companies where plan_ref_id is null;
  if v_cos <> (select companies from _planref_before) then
    raise exception 'عدد الشركات اتغير! % → %',
      (select companies from _planref_before), v_cos;
  end if;
  raise notice 'شركات: % · من غير ربط بباقة: % (متوقع إنهم كلهم لسه، لأن مفيش backfill)',
    v_cos, v_unlinked;

  -- 6.4 مفيش جهاز ولا قيد اتلمس
  select count(*) into v_devices from public.company_devices;
  select count(*) into v_entries from public.gl_journal_entries;
  if v_devices <> (select devices from _planref_before)
     or v_entries <> (select entries from _planref_before) then
    raise exception 'حاجة اتلمست غلط! devices % → % · entries % → %',
      (select devices from _planref_before), v_devices,
      (select entries from _planref_before), v_entries;
  end if;

  raise notice 'تم. الأجهزة % والقيود % زي ما هما.', v_devices, v_entries;
end $$;

commit;

-- ============================================================================
-- ROLLBACK (حرفي، من النسخة المحفوظة)
-- ============================================================================
-- begin;
--   do $$
--   declare r record;
--   begin
--     for r in select def from public.function_backups
--               where taken_at = (select max(taken_at) from public.function_backups)
--     loop execute r.def; end loop;
--   end $$;
--   alter table public.companies drop column if exists plan_ref_id;
-- commit;
-- ============================================================================
--
-- قبل التشغيل — قارن التعريف الحي باللي الملف ده بيعتمد عليه:
--   select md5(pg_get_functiondef('public.subscription_apply_core(uuid,text,text)'::regprocedure)),
--          md5(pg_get_functiondef('public.admin_company_assign_plan(uuid,uuid,text)'::regprocedure));
-- لو النسختين مطابقتين للي في الريبو (202612160030 / 202612160029) يبقى تمام.
-- ============================================================================
