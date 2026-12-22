-- ============================================================================
-- Migration : 202612221000_device_limit_plan_only.sql
-- Purpose   : حد الأجهزة يتبع الباقة **بس** (قرار محمد 2026-12-22).
--
-- قبل التغيير: `register_device(p_device_key, …)` كان بيرجع لسقف المنصة
-- `platform_settings.devices.max_per_user = 3` لو الباقة مفيهاش `max_devices`.
-- القرار: «الحد ييجي من الباقة مش رقم ثابت» → باقة من غير `max_devices`
-- تبقى **بلا حد**.
--
-- اللي بيتغير: بلوك الـfallback بس اتشال من النسخة `p_device_key`. الحد لسه
-- بييجي من `company_plan_limit(company_id,'devices')` (أعلى حد بين شركات
-- المستخدم)، واستثناء حساب الديمو زي ما هو. مفيش أي تغيير في التوقيع ولا في
-- الصلاحيات، ومفيش داتا بتتغير.
--
-- آمنة تتشغل أكتر من مرة (`create or replace`).
-- ============================================================================

CREATE OR REPLACE FUNCTION public.register_device(p_device_key text, p_platform text DEFAULT NULL::text, p_app text DEFAULT NULL::text, p_app_version text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user    uuid := auth.uid();
  v_limit   int;
  v_count   int;
  v_device  public.user_devices;
  v_blocked boolean;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_device_key is null or length(trim(p_device_key)) < 8 then
    raise exception 'device key required' using errcode = '22023';
  end if;

  -- حد الأجهزة تابع للباقة: أعلى حد بين الشركات اللي المستخدم عضو نشط فيها.
  if exists (
       select 1 from public.company_members m
        where m.user_id = v_user
          and m.is_active = true
     ) then
    select max(public.company_plan_limit(m.company_id, 'devices'))
      into v_limit
      from public.company_members m
     where m.user_id = v_user
       and m.is_active = true;
  end if;


  -- حساب الديمو واحد بيتشارك فيه كل الزوار، فأي سقف ثابت بيقفله.
  -- الحد بيتشال لحساب الديمو بس (قرار 2026-12-22: الحد من الباقة؛ باقة من غير
  -- max_devices = بلا حد، ومفيش رجوع لسقف المنصة).
  if exists (
       select 1 from auth.users u
        where u.id = v_user
          and u.email = 'demo@hesaby.app'
     ) then
    v_limit := null;
  end if;

  select * into v_device
    from public.user_devices
   where user_id = v_user and device_key = p_device_key;

  if v_device.id is not null and v_device.is_blocked then
    raise exception 'device_blocked' using errcode = '42501';
  end if;

  if v_device.id is null and v_limit is not null then
    select count(*) into v_count
      from public.user_devices
     where user_id = v_user and not is_blocked;

    if v_count >= v_limit then
      raise exception 'device_limit_reached: % أجهزة مسجلة والحد %', v_count, v_limit
        using errcode = '42501';
    end if;
  end if;

  insert into public.user_devices (user_id, device_key, platform, app, app_version, last_seen_at, last_ip)
  values (
    v_user, p_device_key, p_platform, p_app, p_app_version, now(),
    public.request_header('x-forwarded-for')::inet
  )
  on conflict (user_id, device_key) do update
    set last_seen_at = now(),
        app_version  = coalesce(excluded.app_version, public.user_devices.app_version),
        platform     = coalesce(excluded.platform, public.user_devices.platform),
        app          = coalesce(excluded.app, public.user_devices.app),
        last_ip      = coalesce(excluded.last_ip, public.user_devices.last_ip)
  returning * into v_device;

  return jsonb_build_object(
    'device_id', v_device.id,
    'blocked',   v_device.is_blocked,
    'limit',     v_limit
  );
end;
$function$

