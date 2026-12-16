begin;
do $preflight$
declare
  v_missing text[] := '{}';
  c text;
begin
  foreach c in array array['max_users','max_branches','max_reps','max_products','max_devices'] loop
    if not exists (
      select 1 from information_schema.columns
       where table_schema = 'public' and table_name = 'companies' and column_name = c
    ) then
      v_missing := v_missing || c;
    end if;
  end loop;
  if array_length(v_missing, 1) > 0 then
    raise exception 'preflight: أعمدة ناقصة على public.companies: %', array_to_string(v_missing, ', ');
  end if;
  v_missing := '{}';
  foreach c in array array['label','duration_days','is_active','sort_order','features','updated_at',
                           'max_users','max_branches','max_reps','max_products','max_devices'] loop
    if not exists (
      select 1 from information_schema.columns
       where table_schema = 'public' and table_name = 'subscription_plans' and column_name = c
    ) then
      v_missing := v_missing || ('subscription_plans.' || c);
    end if;
  end loop;
  if array_length(v_missing, 1) > 0 then
    raise exception 'preflight: أعمدة ناقصة على public.subscription_plans: %', array_to_string(v_missing, ', ');
  end if;
  if not exists (select 1 from public.subscription_plans) then
    raise exception 'preflight: public.subscription_plans فاضي — الباقات لازم تكون موجودة قبل فرض الحدود';
  end if;
end
$preflight$;
create table if not exists public.company_devices (
  id            uuid primary key default gen_random_uuid(),
  company_id    uuid not null references public.companies(id) on delete cascade,
  device_key    text not null,
  label         text,
  platform      text not null default 'unknown',
  app           text not null default 'hesaby',
  first_user_id uuid,
  last_user_id  uuid,
  first_seen_at timestamptz not null default now(),
  last_seen_at  timestamptz not null default now(),
  removed_at    timestamptz,
  removed_by    uuid,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create unique index if not exists company_devices_company_key_uq
  on public.company_devices (company_id, device_key);
create index if not exists company_devices_company_active_idx
  on public.company_devices (company_id) where removed_at is null;
comment on table public.company_devices is
  'أجهزة الشركة المسجّلة. صف واحد لكل جهاز، والحذف بـremoved_at عشان المكان يفضى والجهاز يرجع.';
comment on column public.company_devices.device_key is
  'معرّف ثابت على الجهاز نفسه. مش توكن إشعارات — device_tokens حاجة تانية خالص.';
alter table public.company_devices enable row level security;
drop policy if exists company_devices_select_members on public.company_devices;
create policy company_devices_select_members on public.company_devices
  for select to authenticated
  using (public.is_company_member(company_id) or public.is_platform_admin());
revoke insert, update, delete on public.company_devices from authenticated, anon;
grant select on public.company_devices to authenticated;
create or replace function public.company_plan_limit(p_company_id uuid, p_kind text)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select case p_kind
           when 'users'    then c.max_users
           when 'branches' then c.max_branches
           when 'reps'     then c.max_reps
           when 'products' then c.max_products
           when 'devices'  then c.max_devices
         end
    from public.companies c
   where c.id = p_company_id;
$$;
comment on function public.company_plan_limit(uuid, text) is
  'حد الباقة لبند واحد من صف الشركة. NULL = بلا حد، 0 = صفر مسموح.';
create or replace function public.company_usage(p_company_id uuid, p_kind text)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select case p_kind
           when 'users' then
             (select count(*)::int from public.company_members
               where company_id = p_company_id and is_active)
           when 'branches' then
             (select count(*)::int from public.branches
               where company_id = p_company_id and is_active)
           when 'reps' then
             (select count(*)::int from public.sales_reps
               where company_id = p_company_id and is_active)
           when 'products' then
             (select count(*)::int from public.products
               where company_id = p_company_id and is_active)
           when 'devices' then
             (select count(*)::int from public.company_devices
               where company_id = p_company_id and removed_at is null)
         end;
$$;
comment on function public.company_usage(uuid, text) is
  'الاستخدام الحالي لبند واحد: الصفوف النشطة بس (والأجهزة غير المحذوفة).';
create or replace function public.plan_limit_unit(p_kind text, p_n integer)
returns text
language sql
immutable
as $$
  select case
           when p_n is null then null
           when p_n = 1 then case p_kind
             when 'users' then 'مستخدم واحد'   when 'branches' then 'فرع واحد'
             when 'reps'  then 'مندوب واحد'    when 'products' then 'منتج واحد'
             when 'devices' then 'جهاز واحد' end
           when p_n between 2 and 10 then p_n || ' ' || case p_kind
             when 'users' then 'مستخدمين'       when 'branches' then 'فروع'
             when 'reps'  then 'مناديب'         when 'products' then 'منتجات'
             when 'devices' then 'أجهزة' end
           else p_n || ' ' || case p_kind
             when 'users' then 'مستخدمًا'       when 'branches' then 'فرعًا'
             when 'reps'  then 'مندوبًا'        when 'products' then 'منتجًا'
             when 'devices' then 'جهازًا' end
         end;
$$;
comment on function public.plan_limit_unit(text, integer) is
  'صيغة عربية سليمة للعدد مع الوحدة، عشان «1 فروع» متظهرش في رسالة للعميل.';
create or replace function public.plan_limit_message(
  p_company_id uuid,
  p_kind       text,
  p_limit      integer,
  p_usage      integer
)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_col       text;
  v_unit      text;
  v_unit_one  text;
  v_plan      text;
  v_plan_id   uuid;
  v_next_plan text;
  v_next_lim  integer;
  v_head      text;
  v_tail      text;
begin
  v_col := case p_kind
             when 'users' then 'max_users'   when 'branches' then 'max_branches'
             when 'reps'  then 'max_reps'    when 'products' then 'max_products'
             when 'devices' then 'max_devices'
           end;
  v_unit := case p_kind
              when 'users' then 'مستخدمين' when 'branches' then 'فروع'
              when 'reps'  then 'مناديب'   when 'products' then 'منتجات'
              when 'devices' then 'أجهزة'
            end;
  v_unit_one := case p_kind
                  when 'users' then 'مستخدمًا' when 'branches' then 'فرعًا'
                  when 'reps'  then 'مندوبًا'  when 'products' then 'منتجًا'
                  when 'devices' then 'جهازًا'
                end;
  select sp.id, split_part(sp.label, ' — ', 1)
    into v_plan_id, v_plan
    from public.companies c
    join public.subscription_plans sp
      on (sp.id::text = c.plan_id or sp.name = c.plan_id)
   where c.id = p_company_id
   limit 1;
  select split_part(sp.label, ' — ', 1),
         (to_jsonb(sp) ->> v_col)::int
    into v_next_plan, v_next_lim
    from public.subscription_plans sp
   where sp.is_active
     and (v_plan_id is null or sp.id <> v_plan_id)
     and (to_jsonb(sp) ->> v_col) is not null
     and (to_jsonb(sp) ->> v_col)::int > greatest(p_limit, p_usage)
   order by (to_jsonb(sp) ->> v_col)::int asc,
            case when sp.duration_days = 30 then 0 else 1 end,
            sp.sort_order asc
   limit 1;
  if p_limit = 0 then
    v_head := format('باقة %s لا تشمل %s.', coalesce(v_plan, 'الحالية'), v_unit);
  else
    v_head := format('باقة %s تسمح بحد أقصى %s، ولديك %s بالفعل.',
                     coalesce(v_plan, 'الحالية'),
                     public.plan_limit_unit(p_kind, p_limit),
                     p_usage);
  end if;
  if v_next_plan is not null then
    v_tail := format(' رقّي الباقة إلى %s (%s)، أو احذف %s لتوفير مكان.',
                     v_next_plan,
                     public.plan_limit_unit(p_kind, v_next_lim),
                     v_unit_one);
  else
    v_tail := format(' احذف %s لتوفير مكان.', v_unit_one);
  end if;
  return v_head || v_tail;
end;
$$;
comment on function public.plan_limit_message(uuid, text, integer, integer) is
  'نص رفض عربي واضح: الحد كام، هو واصل كام، وباقة إيه ترفعه. الأسماء من جدول الباقات.';
create or replace function public.guard_plan_limit()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_company uuid;
  v_kind    text;
  v_limit   integer;
  v_usage   integer;
  v_exists  boolean := false;
begin
  if auth.uid() is null then
    return new;
  end if;
  if public.is_platform_admin() then
    return new;
  end if;
  if tg_table_name = 'company_members' then
    v_company := new.company_id;
    v_kind    := 'users';
    select exists (select 1 from public.company_members
                    where company_id = v_company and user_id = new.user_id)
      into v_exists;
  elsif tg_table_name = 'sales_reps' then
    v_company := new.company_id;
    v_kind    := 'reps';
    select exists (select 1 from public.sales_reps
                    where company_id = v_company and user_id = new.user_id)
      into v_exists;
  elsif tg_table_name = 'branches' then
    v_company := new.company_id;
    v_kind    := 'branches';
  elsif tg_table_name = 'products' then
    v_company := new.company_id;
    v_kind    := 'products';
  elsif tg_table_name = 'company_devices' then
    v_company := new.company_id;
    v_kind    := 'devices';
    select exists (select 1 from public.company_devices
                    where company_id = v_company and device_key = new.device_key)
      into v_exists;
  else
    return new;
  end if;
  if v_company is null then
    return new;
  end if;
  if v_exists then
    return new;
  end if;
  v_limit := public.company_plan_limit(v_company, v_kind);
  if v_limit is null then
    return new;
  end if;
  if v_kind = 'users'
     and not exists (select 1 from public.company_members where company_id = v_company) then
    return new;
  end if;
  v_usage := public.company_usage(v_company, v_kind);
  if v_usage >= v_limit then
    raise exception '%', public.plan_limit_message(v_company, v_kind, v_limit, v_usage)
      using errcode = 'check_violation',
            hint    = 'PLAN_LIMIT:' || v_kind,
            detail  = format('usage=%s limit=%s kind=%s', v_usage, v_limit, v_kind);
  end if;
  return new;
end;
$$;
comment on function public.guard_plan_limit() is
  'فرض حدود الباقة وقت الإدخال بس. UPDATE مش بيتفحص. NULL = بلا حد.';
drop trigger if exists trg_plan_limit_users    on public.company_members;
create trigger trg_plan_limit_users
  before insert on public.company_members
  for each row execute function public.guard_plan_limit();
drop trigger if exists trg_plan_limit_branches on public.branches;
create trigger trg_plan_limit_branches
  before insert on public.branches
  for each row execute function public.guard_plan_limit();
drop trigger if exists trg_plan_limit_reps     on public.sales_reps;
create trigger trg_plan_limit_reps
  before insert on public.sales_reps
  for each row execute function public.guard_plan_limit();
drop trigger if exists trg_plan_limit_products on public.products;
create trigger trg_plan_limit_products
  before insert on public.products
  for each row execute function public.guard_plan_limit();
drop trigger if exists trg_plan_limit_devices  on public.company_devices;
create trigger trg_plan_limit_devices
  before insert on public.company_devices
  for each row execute function public.guard_plan_limit();
create or replace function public.set_company_plan_limits_on_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_plan public.subscription_plans%rowtype;
begin
  if new.plan_id is null then
    select * into v_plan
      from public.subscription_plans sp
     where sp.is_active
       and coalesce((sp.features ->> 'trial_days')::int, 0) > 0
       and (sp.features ->> 'trial_plan') = 'true'
     order by sp.sort_order asc
     limit 1;
    if v_plan.id is null then
      select * into v_plan
        from public.subscription_plans sp
       where sp.is_active
         and coalesce((sp.features ->> 'trial_days')::int, 0) > 0
         and (sp.features ->> 'package') = 'distributor'
       order by sp.sort_order asc
       limit 1;
    end if;
    if v_plan.id is null then
      select * into v_plan
        from public.subscription_plans sp
       where sp.is_active
         and coalesce((sp.features ->> 'trial_days')::int, 0) > 0
       order by sp.max_users asc nulls last, sp.sort_order asc
       limit 1;
    end if;
  else
    select * into v_plan
      from public.subscription_plans sp
     where sp.id::text = new.plan_id or sp.name = new.plan_id
     order by sp.is_active desc
     limit 1;
  end if;
  if v_plan.id is null then
    return new;
  end if;
  new.max_users    := v_plan.max_users;
  new.max_branches := v_plan.max_branches;
  new.max_reps     := v_plan.max_reps;
  new.max_products := v_plan.max_products;
  new.max_devices  := v_plan.max_devices;
  return new;
end;
$$;
comment on function public.set_company_plan_limits_on_insert() is
  'نسخة الحدود وقت الإسناد لأي شركة جديدة: من باقة التجربة لو plan_id فاضي، وإلا من الباقة المختارة.';
drop trigger if exists trg_company_plan_limits on public.companies;
create trigger trg_company_plan_limits
  before insert on public.companies
  for each row execute function public.set_company_plan_limits_on_insert();
create or replace function public.register_device(
  p_company_id uuid,
  p_device_key text,
  p_platform   text default 'unknown',
  p_app        text default 'hesaby',
  p_label      text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user    uuid := auth.uid();
  v_limit   integer;
  v_usage   integer;
  v_device  public.company_devices%rowtype;
  v_message text;
begin
  if v_user is null then
    raise exception 'PERMISSION_DENIED: تسجيل الجهاز محتاج مستخدم مسجّل'
      using errcode = '42501';
  end if;
  if p_device_key is null or length(btrim(p_device_key)) < 8 then
    raise exception 'VALIDATION_FAILED: device_key مطلوب (8 حروف على الأقل)'
      using errcode = '22023';
  end if;
  if not (public.is_company_member(p_company_id) or public.is_platform_admin()) then
    raise exception 'PERMISSION_DENIED: المستخدم مش عضو في الشركة'
      using errcode = '42501';
  end if;
  perform 1 from public.companies where id = p_company_id for update;
  select * into v_device
    from public.company_devices
   where company_id = p_company_id and device_key = p_device_key;
  v_limit := public.company_plan_limit(p_company_id, 'devices');
  v_usage := public.company_usage(p_company_id, 'devices');
  if v_device.id is not null and v_device.removed_at is null then
    update public.company_devices
       set last_seen_at = now(),
           last_user_id = v_user,
           label        = coalesce(p_label, label),
           platform     = coalesce(nullif(p_platform, ''), platform),
           app          = coalesce(nullif(p_app, ''), app),
           updated_at   = now()
     where id = v_device.id;
    return jsonb_build_object(
      'allowed', true, 'device_id', v_device.id, 'reactivated', false,
      'usage', v_usage, 'limit', v_limit
    );
  end if;
  if v_limit is not null and v_usage >= v_limit then
    v_message := public.plan_limit_message(p_company_id, 'devices', v_limit, v_usage);
    return jsonb_build_object(
      'allowed', false, 'reason', 'device_limit',
      'device_id', v_device.id, 'reactivated', false,
      'usage', v_usage, 'limit', v_limit, 'message', v_message
    );
  end if;
  if v_device.id is not null then
    update public.company_devices
       set removed_at   = null,
           removed_by   = null,
           last_seen_at = now(),
           last_user_id = v_user,
           label        = coalesce(p_label, label),
           updated_at   = now()
     where id = v_device.id;
    return jsonb_build_object(
      'allowed', true, 'device_id', v_device.id, 'reactivated', true,
      'usage', v_usage + 1, 'limit', v_limit
    );
  end if;
  insert into public.company_devices (
    company_id, device_key, label, platform, app, first_user_id, last_user_id
  ) values (
    p_company_id, btrim(p_device_key), p_label,
    coalesce(nullif(p_platform, ''), 'unknown'),
    coalesce(nullif(p_app, ''), 'hesaby'),
    v_user, v_user
  )
  returning * into v_device;
  return jsonb_build_object(
    'allowed', true, 'device_id', v_device.id, 'reactivated', false,
    'usage', v_usage + 1, 'limit', v_limit
  );
end;
$$;
comment on function public.register_device(uuid, text, text, text, text) is
  'تسجيل/تحديث جهاز. بيرجع allowed=false + رسالة عربية لو الحد واقف.';
create or replace function public.revoke_company_device(p_device_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_company uuid;
  v_actor   uuid := auth.uid();
begin
  if v_actor is null then
    raise exception 'PERMISSION_DENIED: محتاج مستخدم مسجّل' using errcode = '42501';
  end if;
  select company_id into v_company
    from public.company_devices
   where id = p_device_id
   for update;
  if v_company is null then
    raise exception 'NOT_FOUND: الجهاز مش موجود' using errcode = 'P0002';
  end if;
  if not (public.is_platform_admin()
          or (public.is_company_member(v_company)
              and public.has_company_role(v_company, array['owner','admin','manager']))) then
    raise exception 'PERMISSION_DENIED: الحذف لصاحب الشركة أو المدير أو أدمن المنصة'
      using errcode = '42501';
  end if;
  update public.company_devices
     set removed_at = now(), removed_by = v_actor, updated_at = now()
   where id = p_device_id and removed_at is null;
  return jsonb_build_object(
    'ok', true, 'device_id', p_device_id,
    'usage', public.company_usage(v_company, 'devices'),
    'limit', public.company_plan_limit(v_company, 'devices')
  );
end;
$$;
comment on function public.revoke_company_device(uuid) is
  'حذف جهاز (removed_at). بيوقف العد فورًا، والجهاز يقدر يرجع لو فيه مكان.';
create or replace function public.company_limits_snapshot(p_company_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_plan text;
begin
  if auth.uid() is null then
    raise exception 'PERMISSION_DENIED: محتاج مستخدم مسجّل' using errcode = '42501';
  end if;
  if not (public.is_company_member(p_company_id) or public.is_platform_admin()) then
    raise exception 'PERMISSION_DENIED: المستخدم مش عضو في الشركة' using errcode = '42501';
  end if;
  select split_part(sp.label, ' — ', 1)
    into v_plan
    from public.companies c
    left join public.subscription_plans sp
      on (sp.id::text = c.plan_id or sp.name = c.plan_id)
   where c.id = p_company_id
   limit 1;
  return jsonb_build_object(
    'plan', v_plan,
    'items', jsonb_build_object(
      'users',    jsonb_build_object('limit', public.company_plan_limit(p_company_id,'users'),    'usage', public.company_usage(p_company_id,'users')),
      'branches', jsonb_build_object('limit', public.company_plan_limit(p_company_id,'branches'), 'usage', public.company_usage(p_company_id,'branches')),
      'reps',     jsonb_build_object('limit', public.company_plan_limit(p_company_id,'reps'),     'usage', public.company_usage(p_company_id,'reps')),
      'products', jsonb_build_object('limit', public.company_plan_limit(p_company_id,'products'), 'usage', public.company_usage(p_company_id,'products')),
      'devices',  jsonb_build_object('limit', public.company_plan_limit(p_company_id,'devices'),  'usage', public.company_usage(p_company_id,'devices'))
    )
  );
end;
$$;
comment on function public.company_limits_snapshot(uuid) is
  'الحد والاستخدام للبنود الخمسة في نداء واحد، بعد فحص العضوية.';
revoke all on function public.register_device(uuid, text, text, text, text) from public, anon;
revoke all on function public.revoke_company_device(uuid) from public, anon;
revoke all on function public.company_plan_limit(uuid, text) from public, anon;
revoke all on function public.company_usage(uuid, text) from public, anon;
revoke all on function public.plan_limit_message(uuid, text, integer, integer) from public, anon;
revoke all on function public.guard_plan_limit() from public, anon;
revoke all on function public.set_company_plan_limits_on_insert() from public, anon;
revoke all on function public.company_limits_snapshot(uuid) from public, anon;
grant execute on function public.register_device(uuid, text, text, text, text) to authenticated;
grant execute on function public.revoke_company_device(uuid) to authenticated;
grant execute on function public.company_limits_snapshot(uuid) to authenticated;
update public.subscription_plans sp
   set max_devices = case sp.features ->> 'package'
                       when 'shop'        then 3
                       when 'merchant'    then 8
                       when 'distributor' then 25
                       else null
                     end,
       updated_at = now()
 where sp.is_active
   and sp.max_devices is null
   and (sp.features ->> 'package') in ('shop', 'merchant', 'distributor', 'chain');
do $verify$
declare
  v_missing text[] := '{}';
  t text;
begin
  foreach t in array array[
    'trg_plan_limit_users','trg_plan_limit_branches','trg_plan_limit_reps',
    'trg_plan_limit_products','trg_plan_limit_devices','trg_company_plan_limits'
  ] loop
    if not exists (select 1 from pg_trigger where tgname = t and not tgisinternal) then
      v_missing := v_missing || ('trigger:' || t);
    end if;
  end loop;
  if not exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname = 'company_devices' and c.relrowsecurity
  ) then
    v_missing := v_missing || 'rls:company_devices';
  end if;
  if exists (
    select 1 from pg_policies
     where schemaname = 'public' and tablename = 'company_devices'
       and cmd in ('INSERT','UPDATE','DELETE','ALL')
  ) then
    v_missing := v_missing || 'policy:write_on_company_devices';
  end if;
  if not has_function_privilege('authenticated',
        'public.register_device(uuid, text, text, text, text)', 'execute') then
    v_missing := v_missing || 'grant:register_device';
  end if;
  if not has_function_privilege('authenticated',
        'public.company_limits_snapshot(uuid)', 'execute') then
    v_missing := v_missing || 'grant:company_limits_snapshot';
  end if;
  if array_length(v_missing, 1) > 0 then
    raise exception 'verify: ناقص %', array_to_string(v_missing, ', ');
  end if;
end
$verify$;
commit;
