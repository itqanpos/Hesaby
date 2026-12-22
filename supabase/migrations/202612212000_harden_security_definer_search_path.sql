-- ============================================================================
-- Migration : 202612212000_harden_security_definer_search_path.sql
-- الحالة     : **مش متنفذة** — مستنية موافقة محمد + تحقق ديفوبس على الحي.
-- Purpose   : تحصين الصلاحيات (مراجعة الأمان، 2026-12-21):
--   1) كل دالة `SECURITY DEFINER` في `public` ناقصها `search_path` بتتقفل على
--      `public, extensions, pg_temp`. من غير التثبيت ده، الدالة بتتنفّذ بصلاحيات
--      المالك لكن بتبحث عن الأسماء في مسار **المنادي**، فأي مخطط يقدر المنادي
--      يكتب فيه وييجي قبل `public` بيخطف الاسم (table/function shadowing).
--      `pg_temp` آخر واحد عشان مايتحطش قبل public.
--   2) كل `view` في `public` بتاخد `security_invoker = true` عشان تحترم RLS
--      وبيانات المستخدم اللي بيقرا، مش صلاحيات المالك.
--
--   الميجريشن **idempotent**: بيلف على الكتالوج وبيعدّل اللي ناقص بس.
--   تشغيله تاني = صفر تغييرات. مفيش أي `grant`/`revoke` هنا، فمحدش بيفقد وصول.
--
--   الأثر المتوقع: صفر تغيير في الصلاحيات. اللي بيتغير هو **مسار البحث** جوه
--   الدوال و**هوية التنفيذ** في الـviews.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1) تثبيت search_path على دوال SECURITY DEFINER
-- ----------------------------------------------------------------------------

do $$
declare
  r     record;
  v_cnt int := 0;
begin
  for r in
    select n.nspname  as schema_name,
           p.proname  as func_name,
           pg_get_function_identity_arguments(p.oid) as func_args
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prosecdef
       and not exists (
         select 1
           from unnest(coalesce(p.proconfig, '{}'::text[])) as cfg
          where cfg like 'search_path=%'
       )
     order by p.proname
  loop
    execute format(
      'alter function %I.%I(%s) set search_path = public, extensions, pg_temp',
      r.schema_name, r.func_name, r.func_args
    );
    v_cnt := v_cnt + 1;
  end loop;

  raise notice 'search_path pinned on % SECURITY DEFINER function(s)', v_cnt;
end $$;

-- ----------------------------------------------------------------------------
-- 2) security_invoker على الـviews
-- ----------------------------------------------------------------------------

do $$
declare
  r     record;
  v_cnt int := 0;
begin
  for r in
    select c.relname as view_name
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
       and c.relkind = 'v'
       and coalesce(array_to_string(c.reloptions, ','), '') not like '%security_invoker%'
     order by c.relname
  loop
    execute format('alter view public.%I set (security_invoker = true)', r.view_name);
    v_cnt := v_cnt + 1;
  end loop;

  raise notice 'security_invoker enabled on % view(s)', v_cnt;
end $$;

commit;
