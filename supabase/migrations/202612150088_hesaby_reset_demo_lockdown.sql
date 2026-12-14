-- ============================================================================
-- 202612150088_hesaby_reset_demo_lockdown.sql
--
-- مقترح — **مش منفذ**. بيقفل `hesaby_reset_demo()` على service_role بس.
--
-- ليه: الدالة SECURITY DEFINER وبتنشئ مستخدمين (auth.users) وشركة كاملة
-- ببياناتها، واشتغلت على قاعدة الإنتاج 2026-12-14. أي دور عنده EXECUTE
-- عليها يقدر يعيد بناء بيانات الديمو أو يلمس auth من غير أي فحص جوه الدالة.
--
-- إيه اللي بيتغيّر: صلاحيات بس. جسم الدالة زي ما هو.
--
-- ليه مفيش فحص جوه الجسم كمان: الدالة SECURITY DEFINER، فأي شرط جوه الجسم
-- لازم يعتمد على claim من الـJWT أو على session_user، والـACL أدق وأبسط
-- وأقل عرضة للخطأ. بعد السحب ده، مفيش دور غير service_role يقدر ينفذها،
-- وده الحد نفسه. لو عايزين شرط جوه الجسم كمان (defense in depth)، ده تعديل
-- على جسم الدالة محتاج التعريف الحالي كامل من `pg_get_functiondef`.
--
-- التطبيق مش بيتأثر: صفحة `/demo` بتعمل sign-in عادي بمستخدم الديمو
-- (demo_entry_page.dart)، ومش بتنادي الدالة دي. إعادة تصفير الديمو بتبقى
-- عملية إدارية من service_role أو من SQL Editor.
-- ============================================================================

begin;

do $$
begin
  if to_regprocedure('public.hesaby_reset_demo()') is null then
    raise exception 'public.hesaby_reset_demo() does not exist';
  end if;
end $$;

revoke all on function public.hesaby_reset_demo() from public, anon, authenticated;
grant execute on function public.hesaby_reset_demo() to service_role;

do $$
begin
  if has_function_privilege('anon', 'public.hesaby_reset_demo()', 'EXECUTE') then
    raise exception 'anon can still execute hesaby_reset_demo()';
  end if;
  if has_function_privilege('authenticated', 'public.hesaby_reset_demo()', 'EXECUTE') then
    raise exception 'authenticated can still execute hesaby_reset_demo()';
  end if;
  if not has_function_privilege('service_role', 'public.hesaby_reset_demo()', 'EXECUTE') then
    raise exception 'service_role lost execute on hesaby_reset_demo()';
  end if;

  raise notice 'hesaby_reset_demo() is service_role only';
end $$;

commit;

-- ---------------------------------------------------------------------------
-- تحقق (استعلام لوحده)
-- ---------------------------------------------------------------------------
-- المتوقع: anon_can = false، authenticated_can = false، service_can = true
--
--   select has_function_privilege('anon', 'public.hesaby_reset_demo()', 'EXECUTE') as anon_can,
--          has_function_privilege('authenticated', 'public.hesaby_reset_demo()', 'EXECUTE') as authenticated_can,
--          has_function_privilege('service_role', 'public.hesaby_reset_demo()', 'EXECUTE') as service_can;
