-- 202612311300_trial_dates_and_limits.sql
--
-- ١) التجربة المجانية بقت ١٤ يوم محفوظة في القاعدة:
--    `trial_ends_at` (اللي التطبيق بيقراه لحالة trial) و`subscribed_until`
--    (اللي لوحة المنصة بتقراه) بياخدوا نفس التاريخ.
-- ٢) حدود التجربة = حدود أرخص باقة مدفوعة، مش الموزع. قبل كده الشركة
--    التجريبية كانت بتاخد ١٥ مستخدم / ١٠ فروع / ٢٥ جهاز / ١٥ مندوب، وباقة
--    «المحل» ٢ مستخدم / فرع واحد / ٣ أجهزة — يعني العميل اللي جرّب بفريقه
--    كان بيتقفل نصه أول ما يدفع.
-- ٣) التجديد أو الإسناد بياخد حدود الباقة المدفوعة المختارة (كان الإسناد بس
--    اللي بينسخ الحدود، والتجديد كان بيسيب حدود التجربة).
-- ٤) تذكير انتهاء التجربة لصاحب الشركة + إشعار للمنصة قبل الانتهاء بـ٣ أيام.

begin;

-- ١) المدة الافتراضية ١٤ يوم بدل ٧
alter table public.companies
  alter column trial_ends_at set default (now() + interval '14 days');

-- ٢) الباقة المرجعية للتجربة: أرخص باقة مدفوعة شهرية مفعّلة.
--    الحدود بتتنسخ مرة واحدة وقت الإنشاء، فلو الأسعار اتغيرت بعدين مفيش شركة
--    قديمة بتتأثر.
create or replace function public.trial_baseline_plan()
returns public.subscription_plans
language sql
stable
security definer
set search_path to 'public'
as $$
  select sp.*
    from public.subscription_plans sp
   where sp.is_active
     and coalesce(sp.price, 0) > 0
     and sp.billing_cycle = 'monthly'
     and coalesce(sp.features ->> 'lifetime', 'false') <> 'true'
   order by sp.price asc, sp.sort_order asc
   limit 1
$$;

comment on function public.trial_baseline_plan() is
  'أرخص باقة مدفوعة شهرية مفعّلة — حدود التجربة بتتنسخ منها عشان الدفع ما يقللش حدود العميل.';

-- ٣) حدود الشركة وقت الإنشاء
create or replace function public.set_company_plan_limits_on_insert()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_plan public.subscription_plans%rowtype;
begin
  if new.plan_id is null then
    -- تجربة: الأساس أرخص باقة مدفوعة، ولو مفيش باقة مدفوعة نرجع لأي باقة
    -- فيها مدة تجربة (السلوك القديم) بدل ما نسيب الشركة بلا حدود.
    v_plan := public.trial_baseline_plan();
    if v_plan.id is null then
      select * into v_plan
        from public.subscription_plans sp
       where sp.is_active
         and coalesce((sp.features ->> 'trial_days')::int, 0) > 0
       order by sp.max_users asc nulls last, sp.sort_order asc
       limit 1;
    end if;
    if v_plan.id is null then
      return new;
    end if;
    -- لوحة المنصة بتعرض «ينتهي» من subscribed_until، فبنحط فيه تاريخ
    -- انتهاء التجربة عشان الصف ما يظهرش «—».
    new.subscribed_until := coalesce(new.subscribed_until, new.trial_ends_at);
  else
    select * into v_plan
      from public.subscription_plans sp
     where sp.id::text = new.plan_id or sp.name = new.plan_id
     order by sp.is_active desc
     limit 1;
    if v_plan.id is null then
      return new;
    end if;
  end if;

  new.max_users          := v_plan.max_users;
  new.max_branches       := v_plan.max_branches;
  new.max_reps           := v_plan.max_reps;
  new.max_products       := v_plan.max_products;
  new.max_devices        := v_plan.max_devices;
  new.max_invoices_month := v_plan.max_invoices_month;
  return new;
end;
$$;

-- ٤) إنشاء الشركة من التطبيق: تاريخ تجربة صريح من الباقة المرجعية
create or replace function public.create_my_company(p_name text)
returns uuid
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_user_id    uuid;
  v_company_id uuid;
  v_branch_id  uuid;
  v_plan       public.subscription_plans%rowtype;
  v_trial_days integer;
  v_trial_end  timestamptz;
begin
  -- ---- 1) Identity ----
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Not authenticated'
      using errcode = '42501';
  end if;

  -- ---- 2) Input validation ----
  if p_name is null or char_length(trim(p_name)) < 1 then
    raise exception 'Company name is required'
      using errcode = '22023';
  end if;

  if char_length(trim(p_name)) > 200 then
    raise exception 'Company name is too long (max 200 characters)'
      using errcode = '22023';
  end if;

  -- ---- 3) Idempotency guard ----
  -- One owned company per user through this RPC. Team members who join via
  -- an invitation keep using the invite flow, not this function.
  if exists (
    select 1
      from public.company_members
     where user_id    = v_user_id
       and role       = 'owner'
       and is_active  = true
  ) then
    raise exception 'User already owns a company'
      using errcode = '23505';
  end if;

  -- ---- 4) Verified identity ----
  -- صاحب الشركة لازم بريده متأكد. الشرط على email_confirmed_at مش على
  -- المزوّد: جوجل بيرجّع البريد متأكد دايمًا، والإيميل/باسورد بيبقى متأكد
  -- بعد لينك التأكيد. الشرط على المزوّد غلط بعد ربط الحسابين، لأن الحساب
  -- الواحد بيبقى فيه identity جوجل وidentity إيميل.
  if not exists (
    select 1
      from auth.users u
     where u.id = v_user_id
       and u.email_confirmed_at is not null
  ) then
    raise exception 'Email is not confirmed yet'
      using errcode = '42501';
  end if;

  -- ---- 5) مدة التجربة ----
  -- من الباقة المرجعية (features.trial_days) و١٤ يوم لو مش محددة. قبل كده
  -- كان default العمود ٧ أيام والباقات مكتوب عليها ١٤، والتجربة كانت بتخلص
  -- بدري من غير ما حد ياخد باله.
  v_plan := public.trial_baseline_plan();
  v_trial_days := coalesce(
    (v_plan.features ->> 'trial_days')::int,
    v_plan.trial_days,
    14
  );
  if v_trial_days < 1 then
    v_trial_days := 14;
  end if;
  v_trial_end := now() + (v_trial_days || ' days')::interval;

  -- ---- 6) Create the company ----
  insert into public.companies (
    name, subscription_status, trial_ends_at, subscribed_until, subscription_started_at
  )
  values (trim(p_name), 'trial', v_trial_end, v_trial_end, now())
  returning id into v_company_id;

  -- ---- 7) Owner membership ----
  insert into public.company_members (company_id, user_id, role)
  values (v_company_id, v_user_id, 'owner');

  -- ---- 8) Default branch ----
  -- The POS and most flows require at least one active branch. We create a
  -- sensible default so the user is immediately productive.
  insert into public.branches (company_id, name)
  values (v_company_id, 'الفرع الرئيسي')
  returning id into v_branch_id;

  -- ---- 9) المخزن الرئيسي ----
  -- الشركة كانت بتتعمل بفرع وبلا أي مخزن، و`create_purchase`/البيع بيرفعوا
  -- `no_main_warehouse` لو مفيش مخزن رئيسي — يعني أول فاتورة شراء أو أول
  -- بيعة بتفشل من غير سبب واضح للمستخدم. بنزرع المخزن مع الفرع الافتراضي.
  insert into public.warehouses (company_id, branch_id, name, kind)
  values (v_company_id, v_branch_id, 'المخزن الرئيسي', 'main');

  return v_company_id;
end;
$function$;

-- ٥) التجديد بياخد حدود الباقة المختارة (كان بيسيب حدود التجربة للأبد)
create or replace function public.admin_renew_subscription(
  p_company_id uuid,
  p_plan_id uuid,
  p_plan_name text,
  p_amount numeric,
  p_expiry_date timestamp with time zone,
  p_tier text default null,
  p_ticket_id uuid default null,
  p_reason text default null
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
  v_plan        public.subscription_plans%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  -- نفس نموذج صلاحيات اللوحة (admin_staff + admin_role_permissions + MFA)،
  -- بدل العلم القديم is_platform_admin. محمد حسابه super_admin فمش هيتأثر.
  perform public.require_admin_permission('subscriptions.write');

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

  if p_plan_id is not null then
    select * into v_plan from public.subscription_plans p where p.id = p_plan_id;
  end if;

  update public.companies c
     set subscription_status     = 'active',
         plan_id                 = coalesce(p_tier, plan_id),
         plan_ref_id             = coalesce(v_plan.id, c.plan_ref_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = coalesce(v_cycle, c.billing_cycle),
         is_lifetime             = v_is_lifetime,
         subscription_started_at = coalesce(c.subscription_started_at, now()),
         is_active               = true,
         -- حدود الباقة المدفوعة بتتنسخ مع التجديد. قبل كده كانت حدود التجربة
         -- (١٥ مستخدم / ١٠ فروع) بتفضل على العميل بعد ما يدفع باقة المحل.
         max_users          = case when v_plan.id is null then c.max_users          else v_plan.max_users          end,
         max_branches       = case when v_plan.id is null then c.max_branches       else v_plan.max_branches       end,
         max_reps           = case when v_plan.id is null then c.max_reps           else v_plan.max_reps           end,
         max_products       = case when v_plan.id is null then c.max_products       else v_plan.max_products       end,
         max_devices        = case when v_plan.id is null then c.max_devices        else v_plan.max_devices        end,
         max_invoices_month = case when v_plan.id is null then c.max_invoices_month else v_plan.max_invoices_month end,
         updated_at              = now()
   where c.id = p_company_id;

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
    company_id, amount, payment_method, notes, created_by, ticket_id
  ) values (
    p_company_id, p_amount, 'cash', v_notes, auth.uid(), p_ticket_id
  );

  perform public.admin_audit(
    p_action       => 'subscription.renew',
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_name,
    p_reason       => coalesce(nullif(trim(p_reason), ''), case when p_ticket_id is null then null
                           else 'تجديد من طلب رقم ' || p_ticket_id::text end),
    p_before       => null,
    p_after        => jsonb_build_object(
                        'plan_id', p_plan_id,
                        'plan_name', v_name,
                        'amount', p_amount,
                        'subscribed_until', v_until,
                        'limits_applied', v_plan.id is not null,
                        'ticket_id', p_ticket_id
                      )
  );
end;
$function$;

-- ٦) الاستخدام: إضافة الأجهزة (اللوحة بتقارنها بحد الباقة)
create or replace function public.company_usage(p_company_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_month_start timestamptz := date_trunc('month', now() at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
begin
  return jsonb_build_object(
    'users',          (select count(*) from public.company_members m where m.company_id = p_company_id and m.is_active),
    'products',       (select count(*) from public.products p where p.company_id = p_company_id),
    'invoices_month', (select count(*) from public.sales s where s.company_id = p_company_id and s.created_at >= v_month_start),
    'branches',       (select count(*) from public.branches b where b.company_id = p_company_id),
    'reps',           (select count(*) from public.sales_reps sr where sr.company_id = p_company_id and sr.is_active),
    'devices',        (select count(*) from public.company_devices d
                        where d.company_id = p_company_id
                          and d.removed_at is null
                          and d.last_seen_at > now() - interval '30 days')
  );
end;
$function$;

-- ٧) حالة الحدود: الأجهزة ضمن المقارنة
create or replace function public.company_limit_status(p_company_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_company public.companies;
  v_usage   jsonb;
  v_exceeded text[] := '{}';
  v_assigned jsonb;
begin
  select * into v_company from public.companies where id = p_company_id;
  if v_company.id is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  v_usage := public.company_usage(p_company_id);

  -- آخر إسناد باقة مسجّل (للاسم والمعرّف فقط، لا للحدود)
  select jsonb_build_object(
           'plan_row_id', a.metadata->>'plan_row_id',
           'plan_name', a.metadata->>'plan_name',
           'plan_label', a.metadata->>'plan_label',
           'assigned_at', a.created_at)
    into v_assigned
    from public.audit_logs a
   where a.entity_type = 'company'
     and a.entity_id = p_company_id
     and a.action = 'company.plan_assigned'
   order by a.created_at desc
   limit 1;

  if v_company.max_users is not null and (v_usage->>'users')::int > v_company.max_users then
    v_exceeded := array_append(v_exceeded, 'users');
  end if;
  if v_company.max_products is not null and (v_usage->>'products')::int > v_company.max_products then
    v_exceeded := array_append(v_exceeded, 'products');
  end if;
  if v_company.max_invoices_month is not null and (v_usage->>'invoices_month')::int > v_company.max_invoices_month then
    v_exceeded := array_append(v_exceeded, 'invoices_month');
  end if;
  if v_company.max_branches is not null and (v_usage->>'branches')::int > v_company.max_branches then
    v_exceeded := array_append(v_exceeded, 'branches');
  end if;
  if v_company.max_reps is not null and (v_usage->>'reps')::int > v_company.max_reps then
    v_exceeded := array_append(v_exceeded, 'reps');
  end if;
  if v_company.max_devices is not null and (v_usage->>'devices')::int > v_company.max_devices then
    v_exceeded := array_append(v_exceeded, 'devices');
  end if;

  return jsonb_build_object(
    'company_id', p_company_id,
    'company_name', v_company.name,
    'plan_id', v_company.plan_id,
    'plan_tier', v_company.plan_id,
    'assigned_plan', v_assigned,
    'usage', v_usage,
    'limits', jsonb_build_object(
      'users', v_company.max_users,
      'products', v_company.max_products,
      'invoices_month', v_company.max_invoices_month,
      'branches', v_company.max_branches,
      'reps', v_company.max_reps,
      'devices', v_company.max_devices
    ),
    'exceeded', to_jsonb(v_exceeded),
    'over_limit', cardinality(v_exceeded) > 0
  );
end;
$function$;

-- ٨) تذكير الانتهاء: التجربة كانت مش داخلة الحساب خالص (subscribed_until فاضي)
create or replace function public.notify_subscription_renewals()
returns integer
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_count   integer := 0;
  v_today   date;
  v_due     date;
  v_days    integer;
  v_tz      text;
  v_key     text;
  v_title   text;
  v_body    text;
  v_end     timestamptz;
  v_is_trial boolean;
  r         record;
begin
  for r in
    select c.id,
           c.name,
           c.timezone,
           c.subscription_status,
           c.trial_ends_at,
           c.subscribed_until,
           c.subscription_end
      from public.companies c
     where coalesce(c.is_lifetime, false) = false
  loop
    -- كل شركة في بلوك لوحدها: `timezone` عمود نص حر، وشركة واحدة بتوقيت
    -- بايظ (أو أي خطأ غير متوقع) ما توقفش التقرير لباقي الشركات.
    begin
      v_is_trial := coalesce(r.subscription_status, 'trial') = 'trial';
      v_end := case
                 when v_is_trial then r.trial_ends_at
                 else coalesce(r.subscribed_until, r.subscription_end, r.trial_ends_at)
               end;
      if v_end is null then
        continue;
      end if;

      v_tz := coalesce(nullif(btrim(r.timezone), ''), 'Africa/Cairo');

      -- توقيت الشركة، مش UTC: الساعة ١١ مساءً في القاهرة لسه «النهاردة»،
      -- وUTC لسه في اليوم اللي قبله.
      v_today := (now() at time zone v_tz)::date;
      v_due   := (v_end at time zone v_tz)::date;
      v_days  := v_due - v_today;

      if v_days > 3 then
        continue;
      end if;

      if v_days < 0 then
        -- الشركة منتهية من زمان: إشعار واحد لكل تاريخ انتهاء، مش كل يوم.
        -- والحد الأدنى -30 يوم عشان أول تشغيل ما يبعثش لكل المتوقفين القدام
        -- مرة واحدة.
        if v_days < -30 then
          continue;
        end if;
        v_title := case when v_is_trial then 'تجربتك انتهت' else 'اشتراكك انتهى' end;
        v_body  := case when v_is_trial then 'التجربة انتهت يوم ' else 'الاشتراك انتهى يوم ' end
                   || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':expired:' || to_char(v_due, 'YYYY-MM-DD');
      elsif v_days = 0 then
        v_title := case when v_is_trial then 'تجربتك بتخلص النهاردة' else 'اشتراكك بينتهي النهاردة' end;
        v_body  := case when v_is_trial then 'التجربة بتخلص يوم ' else 'الاشتراك بينتهي يوم ' end
                   || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':0:' || to_char(v_today, 'YYYY-MM-DD');
      elsif v_days = 3 then
        v_title := case when v_is_trial then 'تجربتك بتخلص بعد 3 أيام' else 'اشتراكك بيتجدد بعد 3 أيام' end;
        v_body  := case when v_is_trial then 'التجربة بتخلص يوم ' else 'الاشتراك بينتهي يوم ' end
                   || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':3:' || to_char(v_today, 'YYYY-MM-DD');
      else
        -- فاضل يوم أو يومين: مفيش إشعار.
        continue;
      end if;

      v_count := v_count + public.notify_roles(
        p_company_id    => r.id,
        p_roles         => array['owner'],
        p_type          => 'subscription_renewal',
        p_severity      => case when v_days <= 0 then 'critical' else 'warning' end,
        p_title         => v_title,
        p_body          => v_body,
        p_route         => 'subscription',
        p_entity_id     => r.id,
        p_dedupe_prefix => v_key
      );

      -- إشعار صاحب المنصة قبل الانتهاء بـ٣ أيام (تجربة أو اشتراك). مفتاح
      -- التكرار: نفس الشركة مرة واحدة كل ٢٠ ساعة، والكرون بيشتغل مرتين في
      -- اليوم فالإشعار بيطلع مرة واحدة.
      if v_days = 3
         and not exists (
           select 1 from public.admin_notifications an
            where an.kind = 'company_expiring'
              and an.entity_id = r.id
              and an.created_at >= now() - interval '20 hours'
         )
      then
        insert into public.admin_notifications (title, message, type, kind, action_url, entity_table, entity_id)
        values (
          case when v_is_trial then 'تجربة شركة بتخلص' else 'اشتراك شركة بينتهي' end,
          r.name || ' — ' ||
            case when v_is_trial then 'التجربة' else 'الاشتراك' end ||
            ' بينتهي يوم ' || to_char(v_due, 'YYYY/MM/DD') || ' (باقي 3 أيام).',
          'company',
          'company_expiring',
          '/companies',
          'companies',
          r.id
        );
      end if;
    exception
      when others then
        continue;
    end;
  end loop;

  return v_count;
end;
$function$;

commit;
