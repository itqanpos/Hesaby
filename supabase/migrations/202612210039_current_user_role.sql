-- 202612210039_current_user_role.sql
-- ٣ منطقها مختلف — current_user_role()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.current_user_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when coalesce(
                  (select p.is_platform_admin from public.profiles p
                    where p.user_id = auth.uid()),
                  false
                ) then 'admin'
           else 'member'
         end;
$function$;

-- md5(prosrc) على الحي: d0aebf1fc8b3860578bed47df4a19518
