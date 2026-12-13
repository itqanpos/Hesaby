-- 202612130064_default_privileges_hardening.sql
--
-- الهدف: منع تراكم منح زايدة لـanon مع كل جدول أو sequence جديد في public.
--
-- خلفية: RLS هو خط الدفاع الحقيقي، لكن فيه عمليات مش بتخضع لـRLS أصلًا (زي
-- TRUNCATE)، فأي منح افتراضي لـanon على الجداول بيتحوّل لثغرة مع أول جدول
-- جديد. الملف ده بيقفل المنح الافتراضي للجديد بس.
--
-- اللي مش بيتغيّر هنا:
--   * الجداول والـsequences الموجودة دلوقتي: default privileges بتأثر على
--     اللي بيتعمل بعد الأمر، مش على الموجود.
--   * الدوال: مراجعة الـACL طلعت إن default ACL بتاع postgres في public مش
--     بيدي anon، وفيه event trigger (revoke_public_execute_on_new_function)
--     بيسحب PUBLIC من أي دالة جديدة.
--   * دوال بتتولد بـsupabase_admin: صلاحياتها الافتراضية ملك الدور ده،
--     وتغييرها محتاج عضوية في الدور (مش متاحة)، فسايبينها كقيد معروف.
--
-- التنفيذ: بيتنفذ بـpostgres (صاحب الميجريشنز).

-- 1) الجداول الجديدة: مفيش أي صلاحية لـanon افتراضيًا.
alter default privileges in schema public revoke all on tables from anon;

-- 2) الـsequences الجديدة: نفس القاعدة.
alter default privileges in schema public revoke all on sequences from anon;

-- 3) مالك تاني لو اتاح: supabase_admin. سايبها تعليق لأنها محتاجة عضوية الدور.
-- alter default privileges for role supabase_admin in schema public revoke all on tables from anon;
-- alter default privileges for role supabase_admin in schema public revoke all on sequences from anon;

-- 4) authenticated زي ما هو: هو محتاج الصلاحيات، والـRLS هي اللي بتحمي الصفوف.

-- 5) تحقق: مفيش default ACL في public بيدي anon أي حاجة على الجداول أو الـsequences.
do $$
declare
  v_bad int;
begin
  select count(*) into v_bad
  from pg_default_acl d
  join pg_namespace n on n.oid = d.defaclnamespace
  where n.nspname = 'public'
    and d.defaclobjtype in ('r', 'S')
    and exists (
      select 1
      from aclexplode(d.defaclacl) a
      where a.grantee = (select oid from pg_roles where rolname = 'anon')
    );

  if v_bad > 0 then
    raise exception 'default privileges still grant anon on % object type(s) in public', v_bad;
  end if;
end $$;

-- 6) تسجيل الحالة الحالية للجداول الموجودة: الأمر ده مش بيغيّرها، بنشوفها بس.
do $$
declare
  v_tables int;
begin
  select count(*) into v_tables
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public'
    and c.relkind = 'r'
    and has_table_privilege('anon', c.oid, 'SELECT');

  raise notice 'public tables anon can still SELECT today (unchanged by this migration): %', v_tables;
end $$;
