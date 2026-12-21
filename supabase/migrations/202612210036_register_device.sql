-- 202612210036_register_device.sql
-- ٣ منطقها مختلف — register_device(p_company_id uuid, p_device_key text, p_platform text, p_app text, p_label text)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.register_device(p_company_id uuid, p_device_key text, p_platform text DEFAULT 'unknown'::text, p_app text DEFAULT 'hesaby'::text, p_label text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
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
$function$;

-- md5(prosrc) على الحي: 0770378036898616f4788524caca8bd3
