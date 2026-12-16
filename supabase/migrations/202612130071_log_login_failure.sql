-- ============================================================================
-- 202612130071_log_login_failure.sql
--
-- `log_login_failure` موجودة على الإنتاج ومش موجودة في `supabase/migrations`،
-- وهي أول دالة في whitelist 075: التطبيق بيناديها قبل تسجيل الدخول
-- (lib/features/auth/data/datasources/auth_remote_datasource.dart) فمحتاجة
-- `anon` EXECUTE.
--
-- المصدر: تصدير من اللايف 2026-12-16 (pg_get_functiondef) — الجسم منقول بالحرف،
-- ومعه نفس توقيع الدالة على الإنتاج:
--   public.log_login_failure(p_email text, p_reason text DEFAULT NULL::text)
--   SECURITY DEFINER · search_path = 'public', 'auth'
--
-- الدالة بتحدّ المحاولات (20 لكل بريد/ساعة، 200 للمنصة، 10 لكل IP) وبعدين
-- بتكتب صف فاشل في `public.login_events`. الحدود دي جزء من الدالة نفسها،
-- مش من التطبيق، فمنسوخة كما هي.
--
-- الاعتماديات:
--   * public.login_events — موجود في 202612130001_baseline_platform_tables.sql ✓
--   * public.request_header(text) — **مش موجود في الريبو**، ومش في baseline
--     2026-12-12 كمان. الدالة plpgsql فبتتعمل عادي من غير التحقق من الجسم،
--     لكن أي نداء ليها هيفشل على قاعدة نضيفة لحد ما `request_header` تتصدّر.
--     متسجّلة كبند مفتوح، مش متصلحة هنا.
--   * auth.users — Supabase.
--
-- الصلاحيات: الدالة دي في whitelist 075، فبتاخد `anon` كمان — وإلا بلوك التحقق
-- في 075 هيفشل ويقول إن الدالة فقدت anon.
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.log_login_failure(p_email text, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_ip    text := split_part(coalesce(public.request_header('x-forwarded-for'), ''), ',', 1);
begin
  -- شكل بريد فقط، ولا شيء آخر
  if v_email = '' or length(v_email) > 254 or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    return;
  end if;

  -- حد لكل بريد ولكل المنصة في الساعة (يمنع استخدامها لتضخيم الجدول)
  if (select count(*) from public.login_events e
       where lower(e.email) = v_email and not e.success
         and e.created_at >= now() - interval '1 hour') >= 20 then
    return;
  end if;
  if (select count(*) from public.login_events e
       where not e.success and e.created_at >= now() - interval '1 hour') >= 200 then
    return;
  end if;

  -- حد لكل عنوان IP: ١٠ محاولات في الساعة (يمنع مصدر واحد من ملء الحصة العامة)
  if v_ip ~ '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'
     and (select count(*) from public.login_events e
           where not e.success and e.ip = v_ip::inet
             and e.created_at >= now() - interval '1 hour') >= 10 then
    return;
  end if;

  insert into public.login_events (user_id, email, success, reason, ip, user_agent)
  values (
    (select u.id from auth.users u where lower(u.email) = v_email limit 1),
    v_email,
    false,
    left(coalesce(nullif(btrim(p_reason), ''), 'invalid_credentials'), 200),
    case when v_ip ~ '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' then v_ip::inet else null end,
    left(public.request_header('user-agent'), 300)
  );
end;
$function$;

grant execute on function public.log_login_failure(text, text) to authenticated, service_role, anon;

commit;
