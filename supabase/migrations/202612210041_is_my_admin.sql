-- 202612210041_is_my_admin.sql
-- ٣ منطقها مختلف — is_my_admin()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.is_my_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
           (select p.is_platform_admin from public.profiles p
             where p.user_id = auth.uid()),
           false
         );
$function$;

-- md5(prosrc) على الحي: 8e0610208b3e88d2559abcb638802416
