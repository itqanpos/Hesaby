-- 2030: شيل أربع دوال مكسورة بتقرا أعمدة مش موجودة في public.profiles
--
-- المشكلة:
--   public.profiles أعمدةها الحقيقية: user_id, full_name, phone, created_at,
--   updated_at, is_platform_admin, is_platform_staff.
--   مفيش فيها `id` ولا `role` ولا `tenant_id`.
--
--   الدوال الأربعة دول كلهم بيقروا الأعمدة الغلط، فأي نداء ليهم بيرمي
--   `column ... does not exist` (مش بيرجع false/null):
--     is_super_admin()       -> profiles.role      + profiles.id
--     get_user_tenant_id()   -> profiles.tenant_id + profiles.id
--     get_my_role()          -> profiles.role      + profiles.id
--     get_all_tenants_data() -> profiles.tenant_id + profiles.role
--
-- ليه بنشيلهم مش بنصلحهم:
--   البدائل السليمة موجودة وشغالة بالفعل:
--     current_user_is_admin() -> select is_platform_admin ... where user_id = auth.uid()
--     get_my_tenant_id()      -> tenant من request.jwt.claims -> app_metadata
--   ومفيش أي مستدعي في الحي (اتأكد من ديفوبس):
--     - pg_proc.prosrc: صفر دالة تانية بتناديهم
--     - pg_policies:    صفر policy بتستخدمهم
--     - التطبيق:        صفر من 74 اسم RPC مستخدم في lib/
--     - Edge functions: صفر
--   و get_all_tenants_data كانت ممنوحة لـ authenticated وبتكشف بيانات كل
--   الشركات — شيلها بيقفل ثغرة كمان.
--
-- الجارد تحت بيفشل الميجريشن بصوت عالي لو ظهر مستدعي بين التطبيق والتنفيذ،
-- بدل ما يكسر شاشة في الإنتاج.

begin;

do $guard$
declare
  v_functions constant text[] := array[
    'is_super_admin',
    'get_user_tenant_id',
    'get_my_role',
    'get_all_tenants_data'
  ];
  v_hits text;
begin
  -- 1) دوال تانية لسه بتناديهم؟
  select string_agg(distinct p.proname, ', ') into v_hits
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname::text <> all (v_functions)
    and p.prosrc ~* '\m(is_super_admin|get_user_tenant_id|get_my_role|get_all_tenants_data)\s*\(';

  if v_hits is not null then
    raise exception
      'ميجريشن 2030 متوقف: دوال لسه بتنادي المدى المكسور: %', v_hits;
  end if;

  -- 2) policy بتستخدمهم؟
  select string_agg(schemaname || '.' || tablename || ':' || policyname, ', ')
    into v_hits
  from pg_policies
  where coalesce(qual, '') || coalesce(with_check, '') ~*
        '(is_super_admin|get_user_tenant_id|get_my_role|get_all_tenants_data)';

  if v_hits is not null then
    raise exception
      'ميجريشن 2030 متوقف: policies لسه بتستخدم المدى المكسور: %', v_hits;
  end if;

  -- 3) view بتستخدمهم؟
  select string_agg(schemaname || '.' || viewname, ', ') into v_hits
  from pg_views
  where schemaname = 'public'
    and definition ~*
        '(is_super_admin|get_user_tenant_id|get_my_role|get_all_tenants_data)';

  if v_hits is not null then
    raise exception
      'ميجريشن 2030 متوقف: views لسه بتستخدم المدى المكسور: %', v_hits;
  end if;
end
$guard$;

-- سحب الصلاحيات قبل الشيل (revoke على دالة مش موجودة بيرمي، فبنلفّه)
do $revoke$
begin
  if to_regprocedure('public.is_super_admin()') is not null then
    execute 'revoke all on function public.is_super_admin() from public, anon, authenticated, service_role';
  end if;
  if to_regprocedure('public.get_user_tenant_id()') is not null then
    execute 'revoke all on function public.get_user_tenant_id() from public, anon, authenticated, service_role';
  end if;
  if to_regprocedure('public.get_my_role()') is not null then
    execute 'revoke all on function public.get_my_role() from public, anon, authenticated, service_role';
  end if;
  if to_regprocedure('public.get_all_tenants_data()') is not null then
    execute 'revoke all on function public.get_all_tenants_data() from public, anon, authenticated, service_role';
  end if;
end
$revoke$;

drop function if exists public.is_super_admin();
drop function if exists public.get_user_tenant_id();
drop function if exists public.get_my_role();
drop function if exists public.get_all_tenants_data();

-- تحقق: الأربعة مش موجودين، والبدائل السليمة لسه موجودة
do $verify$
declare
  v_left text;
begin
  select string_agg(f, ', ') into v_left
  from unnest(array[
    'is_super_admin()',
    'get_user_tenant_id()',
    'get_my_role()',
    'get_all_tenants_data()'
  ]) f
  where to_regprocedure('public.' || f) is not null;

  if v_left is not null then
    raise exception 'ميجريشن 2030: الدوال دي لسه موجودة: %', v_left;
  end if;

  if to_regprocedure('public.current_user_is_admin()') is null then
    raise exception 'ميجريشن 2030: current_user_is_admin() مش موجودة — البديل السليم ضاع';
  end if;
  if to_regprocedure('public.get_my_tenant_id()') is null then
    raise exception 'ميجريشن 2030: get_my_tenant_id() مش موجودة — البديل السليم ضاع';
  end if;
end
$verify$;

commit;
