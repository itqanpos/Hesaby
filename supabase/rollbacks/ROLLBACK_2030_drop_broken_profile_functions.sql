-- ROLLBACK لميجريشن 2030 (202612212030_drop_broken_profile_functions.sql)
--
-- بيرجّع الأربع دوال **بأجسامهم الحالية في الحي حرفيًا** — بما إنهم مكسورين
-- (بيقروا أعمدة مش موجودة في public.profiles). ده مقصود: الـrollback بيرجّع
-- حالة ما قبل التغيير بالظبط، مش بيصلّحها. لو عايزين نسخة سليمة، دي ميجريشن
-- تانية مستقلة.
--
-- الصلاحيات زي ما هي في ميجريشن 202612160016: مسحوبة من public و anon،
-- وممنوحة لـ authenticated و service_role.

begin;

CREATE OR REPLACE FUNCTION public.is_super_admin()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare
    v_role text;
begin
    select role into v_role
    from public.profiles
    where id = auth.uid();
    return v_role = 'super_admin';
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_user_tenant_id()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare
    v_tenant_id uuid;
begin
    select tenant_id into v_tenant_id
    from public.profiles
    where id = auth.uid();
    return v_tenant_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_my_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
    SELECT role FROM public.profiles WHERE id = auth.uid();
$function$;

CREATE OR REPLACE FUNCTION public.get_all_tenants_data()
 RETURNS TABLE(id uuid, name text, email text, plan text, expires_at date, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
    return query
    select t.id, t.name, p.email, t.plan, t.expires_at, t.created_at
    from public.tenants t
    left join public.profiles p on p.tenant_id = t.id and p.role = 'admin'
    order by t.created_at desc;
end;
$function$;

revoke all on function public.is_super_admin() from public, anon;
grant execute on function public.is_super_admin() to authenticated, service_role;

revoke all on function public.get_user_tenant_id() from public, anon;
grant execute on function public.get_user_tenant_id() to authenticated, service_role;

revoke all on function public.get_my_role() from public, anon;
grant execute on function public.get_my_role() to authenticated, service_role;

revoke all on function public.get_all_tenants_data() from public, anon;
grant execute on function public.get_all_tenants_data() to authenticated, service_role;

commit;
