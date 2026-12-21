-- 202612210045_guard_platform_admin_flag.sql
-- ٣ منطقها مختلف — guard_platform_admin_flag()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.guard_platform_admin_flag()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.is_platform_admin is distinct from old.is_platform_admin then
    -- ✅ الإصلاح: الاعتماد على دور قاعدة البيانات بدلاً من auth.uid() فقط
    if current_user in ('postgres', 'supabase_admin', 'service_role') then
      return new;
    end if;

    -- إذا كان المستخدم العادي يحاول التعديل، نتحقق إذا كان أدمن بالفعل
    if not exists (
      select 1
        from public.profiles p
       where p.user_id = auth.uid()
         and p.is_platform_admin = true
    ) then
      raise exception
        'Only an existing platform admin can change is_platform_admin'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  return new;
end;
$function$;

-- md5(prosrc) على الحي: db1264b645528fe59b2cff180ae8ecb7
