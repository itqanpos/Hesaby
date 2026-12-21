-- 202612210042_create_admin_notification.sql
-- ٣ منطقها مختلف — create_admin_notification(p_title text, p_message text, p_type text, p_action_url text)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.create_admin_notification(p_title text, p_message text, p_type text, p_action_url text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('notifications.send');

  insert into public.admin_notifications (title, message, type, action_url)
  values (p_title, p_message, p_type, p_action_url);
end;
$function$;

-- md5(prosrc) على الحي: 018e5087d57aed61538a5c87e500f74e
