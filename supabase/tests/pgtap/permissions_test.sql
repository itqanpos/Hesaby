-- ============================================================================
-- permissions_test.sql — اختبارات pgTAP لثوابت الصلاحيات.
--
-- قراءة فقط: كل حاجة جوه transaction وبتترجع بـrollback، ومفيش أي جدول
-- بيانات بيتلمس. بتتشغّل على قاعدة مؤقتة في CI أو على مشروع اختبار.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f permissions_test.sql
--
-- ليه pgTAP: بيطلّع نتيجة واضحة لكل تأكيد (ok/not ok) بدل ما نقرا جدول
-- ملاحظات ونفسّره كل مرة.
-- ============================================================================

begin;

select plan(6);

-- 1) كل جدول في public مفعّل عليه RLS (ما عدا جداول الإكستنشنز).
select ok(
    not exists (
        select 1
        from pg_catalog.pg_class c
        join pg_catalog.pg_namespace n on n.oid = c.relnamespace
        where n.nspname = 'public'
          and c.relkind = 'r'
          and not c.relrowsecurity
          and c.relname not in ('spatial_ref_sys', 'pg_stat_statements')
    ),
    'كل جداول public مفعّل عليها RLS'
);

-- 2) مفيش سياسة مفتوحة (USING true) على جدول فيه company_id.
select ok(
    not exists (
        select 1
        from pg_catalog.pg_policies p
        where p.schemaname = 'public'
          and exists (
                select 1 from information_schema.columns col
                where col.table_schema = 'public'
                  and col.table_name = p.tablename
                  and col.column_name = 'company_id'
          )
          and (
                btrim(btrim(coalesce(p.qual, '')), '()') = 'true'
             or btrim(btrim(coalesce(p.with_check, '')), '()') = 'true'
          )
          and not exists (
                select 1 from pg_catalog.unnest(p.roles) as r(role_name)
                where r.role_name::text = 'service_role'
          )
    ),
    'مفيش سياسة مفتوحة على جداول فيها company_id'
);

-- 3) كل جدول فيه company_id عنده سياسة بتفلتر على company_id.
select ok(
    not exists (
        select 1
        from (
            select distinct col.table_name
            from information_schema.columns col
            where col.table_schema = 'public'
              and col.column_name = 'company_id'
        ) t
        where not exists (
            select 1
            from pg_catalog.pg_policies p
            where p.schemaname = 'public'
              and p.tablename = t.table_name
              and (
                    coalesce(p.qual, '') like '%company_id%'
                 or coalesce(p.with_check, '') like '%company_id%'
              )
        )
    ),
    'كل جدول فيه company_id عنده سياسة بتفلتر عليه'
);

-- 4) أخطر فحص: مفيش دالة SECURITY DEFINER بتعدّل بيانات ومتاحة لـ authenticated.
--    (دي الفئة اللي كانت فيها delete_tenant.)
select ok(
    not exists (
        select 1
        from pg_catalog.pg_proc p
        join pg_catalog.pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and p.prosecdef
          and p.prosrc ~* '(delete[[:space:]]+from|insert[[:space:]]+into|update[[:space:]]+[a-z_"[:space:]]+set|truncate[[:space:]])'
          and exists (select 1 from pg_catalog.pg_roles pr where pr.rolname = 'authenticated')
          and has_function_privilege('authenticated'::name, p.oid, 'EXECUTE')
    ),
    'مفيش دالة SECURITY DEFINER بتكتب بيانات ومتاحة لأي مستخدم مسجّل'
);

-- 5) مفيش دالة SECURITY DEFINER من غير search_path محدّد.
select ok(
    not exists (
        select 1
        from pg_catalog.pg_proc p
        join pg_catalog.pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and p.prosecdef
          and not exists (
                select 1
                from pg_catalog.unnest(coalesce(p.proconfig, '{}'::text[])) as cfg(setting)
                where cfg.setting like 'search_path=%'
          )
    ),
    'كل دوال SECURITY DEFINER عندها search_path محدّد'
);

-- 6) مفيش جدول في public مسموح فيه INSERT/UPDATE/DELETE لـ anon.
--    (anon = زائر من غير تسجيل دخول. أي كتابة ليه = باب خلفي.)
select ok(
    not exists (
        select 1
        from information_schema.role_table_grants g
        where g.table_schema = 'public'
          and g.grantee = 'anon'
          and g.privilege_type in ('INSERT', 'UPDATE', 'DELETE')
    ),
    'anon مالوش صلاحية كتابة على أي جدول في public'
);

select * from finish();

rollback;
