-- 202612210046_get_admin_users.sql
-- ٣ منطقها مختلف — get_admin_users()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.get_admin_users()
 RETURNS TABLE(user_id uuid, full_name text, email text, is_platform_admin boolean, is_platform_staff boolean, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_platform_admin() then
    raise exception 'Access denied: platform admin only';
  end if;

  return query
  select 
    p.user_id, 
    p.full_name, 
    u.email::text, 
    p.is_platform_admin, 
    p.is_platform_staff,
    p.created_at
  from public.profiles p
  join auth.users u on u.id = p.user_id
  order by p.created_at desc;
end;
$function$;

-- md5(prosrc) على الحي: a65789bf698c898758cdb7e2d78c0033
