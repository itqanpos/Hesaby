-- 202612210037_register_device.sql
-- ٣ منطقها مختلف — register_device(p_device_key text, p_platform text, p_app text, p_app_version text)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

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

  select coalesce((value #>> '{}')::int, 3) into v_limit
    from public.platform_settings where key = 'devices.max_per_user';
  v_limit := coalesce(v_limit, 3);

  -- حساب الديمو واحد بيتشارك فيه كل الزوار، فأي سقف ثابت بيقفله.
  -- الحد بيتشال له بس؛ `platform_settings` لكل المستخدمين زي ما هي.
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
$function$;

-- md5(prosrc) على الحي: d6d3c2362a0bfd546f5b097635889207
