-- ============================================================================
-- 202612140075_revoke_anon_execute.sql
--
-- تعديل 2026-12-16: الـwhitelist بقى 7 بدل 9. الدالتين `get_my_tenant_id`
-- و`get_my_tenant` اتشالوا لأنهم بيقروا `profiles.tenant_id` و`profiles.deleted_at`
-- والعمودين مش موجودين على الإنتاج (بيتشالوا من القاعدة في 202612160004).
-- النسخة اللي اتنفذت فعليًا 2026-12-14 كانت بـ9؛ الفرق في الـwhitelist بس، مش
-- في منطق السحب. `log_login_failure` بقى له تعريف في 202612130071، فالسلسلة مكتملة.
-- اتنفذت على الإنتاج 2026-12-14 (بعد مراجعة تقنية للنسخة الأولى).
--
-- المشكلة (مقاسة على الإنتاج 2026-12-14): 133 دالة في public الـanon عنده
-- عليها EXECUTE، منهم 15 admin_*. السبب منح PUBLIC الافتراضي ومنح anon
-- الصريح، وأصل المشكلة إن default privileges لصف supabase_admin بيدي anon
-- لأي دالة جديدة تتعمل من SQL Editor.
--
-- اللي الملف ده بيعمله، بالترتيب، كله في معاملة واحدة:
--   1. يسحب EXECUTE من PUBLIC و anon عن كل دوال public ما عدا whitelist.
--   2. يثبّت EXECUTE لـauthenticated و service_role على كل دالة لمسها، عشان
--      سحب منح PUBLIC ما يكسرش المستخدمين المعلّمين.
--   3. يتحقق جوه نفس المعاملة: لو أي دالة خارج الـwhitelist لسه عليها anon،
--      أو أي دالة من الـwhitelist فقدت anon، يرفع exception والكل بيترجع.
--   4. يعدّل event trigger بتاع 070 عشان يسحب من anon كمان مش public بس،
--      لأن ده اللي بيمنع تكرار المشكلة من غير عضوية الدور supabase_admin.
--
-- الـwhitelist = الدوال اللي لازم anon يفضل قادر ينفذها:
--   * log_login_failure — التطبيق بيناديها قبل الجلسة
--     (lib/features/auth/data/datasources/auth_remote_datasource.dart:57).
--   * 8 دوال مساعدة بتتنادى جوه سياسات RLS. Postgres بيتحقق من EXECUTE
--     للمستخدم اللي بيسأل، فسحبها من anon بيخلي أي قراءة مجهولة على جدول
--     سياسته بتنادي واحدة منهم ترجع permission denied for function بدل صفوف.
--
-- اللي مش بيمسّه: أي جسم دالة، أي جدول، أي سياسة، أي بيانات. صلاحيات بس.
--
-- ملاحظة تشغيلية: الدوال الجديدة اللي هتتعمل من SQL Editor هتبقى مقفولة على
-- anon افتراضيًا بعد الخطوة 4. لو احتجت دالة جديدة للتطبيق قبل تسجيل الدخول،
-- اعمل grant صريح لـanon عليها بعد إنشائها، وسجّلها في الـwhitelist هنا.
-- ============================================================================

begin;

do $$
declare
  v_sig   text;
  v_name  text;
  v_count int := 0;
  v_keep  text[] := array[
    -- log_login_failure — تعريفها في 202612130071 (مصدّرة من اللايف 16 ديسمبر).
    'log_login_failure',
    'has_company_role',
    'is_company_member',
    'is_company_manager',
    'current_user_role',
    'current_user_company_ids',
    'is_my_admin'
  ];
begin
  for v_sig, v_name in
    select p.oid::regprocedure::text, p.proname
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and has_function_privilege('anon', p.oid, 'EXECUTE')
       and not (p.proname = any (v_keep))
     order by p.proname
  loop
    execute format('grant execute on function %s to authenticated, service_role', v_sig);
    execute format('revoke all on function %s from public, anon', v_sig);
    v_count := v_count + 1;
  end loop;

  raise notice 'revoked anon execute on % function(s)', v_count;
end $$;

-- ---------------------------------------------------------------------------
-- تحقق داخل نفس المعاملة: أي فشل هنا بيرجع كل اللي فوق.
-- ---------------------------------------------------------------------------
do $$
declare
  v_bad   text;
  v_lost  text;
  v_keep  text[] := array[
    -- log_login_failure — تعريفها في 202612130071 (مصدّرة من اللايف 16 ديسمبر).
    'log_login_failure',
    'has_company_role',
    'is_company_member',
    'is_company_manager',
    'current_user_role',
    'current_user_company_ids',
    'is_my_admin'
  ];
begin
  select string_agg(p.oid::regprocedure::text, ', ' order by p.proname)
    into v_bad
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and has_function_privilege('anon', p.oid, 'EXECUTE')
     and not (p.proname = any (v_keep));

  if v_bad is not null then
    raise exception 'still anon-executable outside the whitelist: %', v_bad;
  end if;

  -- الدوال المساعدة لازم تفضل متاحة لـanon، وإلا سياسات RLS هتكسر القراءة المجهولة.
  select string_agg(k, ', ') into v_lost
    from unnest(v_keep) k
   where not exists (
     select 1
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.proname = k
        and has_function_privilege('anon', p.oid, 'EXECUTE')
   );

  if v_lost is not null then
    raise exception 'whitelisted function(s) lost anon execute: %', v_lost;
  end if;

  raise notice 'verification passed';
end $$;

-- ---------------------------------------------------------------------------
-- جذر المشكلة: الدوال الجديدة لازم تتعمل مقفولة على anon، مش على public بس.
-- نفس event trigger بتاع 070، بس بيسحب من anon كمان.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.revoke_public_execute_on_new_function()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  r record;
begin
  for r in
    select c.object_identity
      from pg_event_trigger_ddl_commands() c
     where c.object_type = 'function'
       and c.schema_name = 'public'
       and not c.in_extension
  loop
    begin
      execute format('revoke execute on function %s from public, anon', r.object_identity);
    exception when others then
      null;
    end;
  end loop;
end;
$function$;

commit;

-- ---------------------------------------------------------------------------
-- تحقق نهائي بعد الـcommit (استعلام لوحده، مش جزء من المعاملة)
-- ---------------------------------------------------------------------------
-- المتوقع: 9 صفوف بس، هما الـwhitelist.
--
--   select p.proname, pg_get_function_identity_arguments(p.oid) as args
--     from pg_proc p
--     join pg_namespace n on n.oid = p.pronamespace
--    where n.nspname = 'public'
--      and has_function_privilege('anon', p.oid, 'EXECUTE')
--    order by 1;
