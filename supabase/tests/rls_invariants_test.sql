-- ============================================================================
-- Test : rls_invariants_test.sql
-- Purpose : فحص ثوابت الأمان في قاعدة البيانات — من غير أي بيانات تجريبية.
--
-- الفكرة: الاختبار ده مايختبرش «هل الشركة A بتشوف شركة B» بمعرّفات مستخدمين
-- حقيقية (ده محتاج نسخة اختبار فيها مستخدمين لكل شركة). اللي بيختبره هو
-- الضمانات اللي لو اتكسرت يبقى فيه ثغرة، وكلها بتتقرأ من كتالوج Postgres:
--
--   1) كل جدول في public مفعّل عليه RLS.
--   2) مفيش سياسة مفتوحة USING (true) / WITH CHECK (true) على جدول فيه company_id.
--   3) كل جدول فيه company_id عنده سياسة بتذكر company_id.
--   4) كل دالة SECURITY DEFINER في public عندها search_path محدّد.
--   5) مفيش دالة SECURITY DEFINER بتعدّل بيانات ومسموح لـ authenticated ينفّذها.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f rls_invariants_test.sql
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v strict=1 -f rls_invariants_test.sql
--
-- الوضع الافتراضي: تقرير فقط — بيطبع النتائج ومايفشلش. لما نتأكد إن القاعدة
-- نضيفة (أو نضيف الاستثناءات المقصودة) نشغّله بـstrict=1 فيبقى بوابة تمنع
-- أي تراجع.
--
-- القواعد
-- * كله جوه transaction وبيترجع بـrollback: مفيش أي أثر على الداتا.
-- * قراءة فقط من الكتالوج — مابيلمسش أي جدول بيانات.
-- * مفيش أي `pg_catalog.` على تعبيرات مش دوال (coalesce / nullif / case
--   مش دوال، ومينفعش يتكتب قبلهم اسم الـschema).
-- ============================================================================

\set ON_ERROR_STOP on

\if :{?strict}
\else
 \set strict 0
\endif

begin;

-- وضع strict: 0 = تقرير فقط، 1 = يفشل لو فيه أي نتيجة
select set_config('test.strict', :'strict', true);

create temp table rls_findings (
    kind   text,
    object text,
    detail text
) on commit drop;

-- ----------------------------------------------------------------------------
-- 1) جداول public من غير RLS
-- ----------------------------------------------------------------------------
insert into rls_findings (kind, object, detail)
select 'rls_disabled', c.relname, 'الجدول مفعّل عليه RLS؟ لا'
from pg_catalog.pg_class c
join pg_catalog.pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind = 'r'
  and not c.relrowsecurity
  -- جداول الإكستنشنز مش بتاعتنا ومش بنتحكم في RLS بتاعها.
  and c.relname not in ('spatial_ref_sys', 'pg_stat_statements');

-- ----------------------------------------------------------------------------
-- 2) سياسات مفتوحة على جداول فيها company_id
--    (USING true أو WITH CHECK true = أي مستخدم مسجّل بيشوف كل الشركات)
--    بنشيل الأقواس والمسافات عشان (true) و true يتعاملوا زي بعض.
-- ----------------------------------------------------------------------------
insert into rls_findings (kind, object, detail)
select 'policy_always_true',
       p.tablename || '.' || p.policyname,
       'سياسة مفتوحة (' || p.cmd || ') على جدول فيه company_id'
from pg_catalog.pg_policies p
where p.schemaname = 'public'
  and exists (
        select 1
        from information_schema.columns col
        where col.table_schema = 'public'
          and col.table_name = p.tablename
          and col.column_name = 'company_id'
  )
  and (
        btrim(btrim(coalesce(p.qual, '')), '()') = 'true'
     or btrim(btrim(coalesce(p.with_check, '')), '()') = 'true'
  )
  and not exists (
        select 1
        from pg_catalog.unnest(p.roles) as r(role_name)
        where r.role_name::text = 'service_role'
  );

-- ----------------------------------------------------------------------------
-- 3) جداول فيها company_id ومفيش سياسة بتذكر company_id
-- ----------------------------------------------------------------------------
insert into rls_findings (kind, object, detail)
select 'policy_missing_company_filter', t.table_name, 'مفيش سياسة بتفلتر على company_id'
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
);

-- ----------------------------------------------------------------------------
-- 4) دوال SECURITY DEFINER من غير search_path محدّد
--    (ده اللي بيسمح بهجوم search_path على دالة بتشتغل بصلاحيات المالك)
-- ----------------------------------------------------------------------------
insert into rls_findings (kind, object, detail)
select 'definer_without_search_path', p.proname, 'SECURITY DEFINER بدون search_path'
from pg_catalog.pg_proc p
join pg_catalog.pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.prosecdef
  and not exists (
        select 1
        from pg_catalog.unnest(coalesce(p.proconfig, '{}'::text[])) as cfg(setting)
        where cfg.setting like 'search_path=%'
  );

-- ----------------------------------------------------------------------------
-- 5) دوال SECURITY DEFINER بتعدّل بيانات، وأي مستخدم مسجّل يقدر يناديها
--    ده أخطر فحص في الملف: الدالة بتشتغل بصلاحيات المالك وبتتخطى RLS، فلو
--    دور client (authenticated) يقدر ينفّذها، أي حساب عادي يقدر يعدّل أو
--    يمسح صفوف مش بتاعته — من غير أي hijack ولا search_path.
--    (البداية دايمًا من «مين يقدر يناديها»، وبعدها «بتعمل إيه».)
-- ----------------------------------------------------------------------------
insert into rls_findings (kind, object, detail)
select 'definer_writes_executable_by_client',
       n.nspname || '.' || p.proname,
       'SECURITY DEFINER بتعدّل بيانات، ومتاحة لـ authenticated'
from pg_catalog.pg_proc p
join pg_catalog.pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.prosecdef
  and p.prosrc ~* '(delete[[:space:]]+from|insert[[:space:]]+into|update[[:space:]]+[a-z_"[:space:]]+set|truncate[[:space:]])'
  and exists (select 1 from pg_catalog.pg_roles pr where pr.rolname = 'authenticated')
  and has_function_privilege('authenticated'::name, p.oid, 'EXECUTE');

-- ----------------------------------------------------------------------------
-- التقرير
-- ----------------------------------------------------------------------------
select kind, object, detail
from rls_findings
order by kind, object;

-- ----------------------------------------------------------------------------
-- قائمة مراجعة: كل دوال SECURITY DEFINER في public ومين يقدر ينفّذها.
-- مش «نتائج» — دي قائمة كاملة عشان تتراجع واحدة واحدة. أي دالة عليها «نعم»
-- محتاجة قرار: تفضل متاحة للعميل، ولا تتقفل على service_role.
-- (الدوال اللي بتقرا بيانات كل الشركات زي get_all_tenants_data مابتنمسكش
-- بقاعدة نصية — بتظهر هنا وبتتراجع بالإيد.)
-- ----------------------------------------------------------------------------
select n.nspname || '.' || p.proname as func,
       pg_catalog.pg_get_function_identity_arguments(p.oid) as args,
       case
           when exists (select 1 from pg_catalog.pg_roles pr where pr.rolname = 'authenticated')
           then has_function_privilege('authenticated'::name, p.oid, 'EXECUTE')
           else false
       end as authenticated_can_execute
from pg_catalog.pg_proc p
join pg_catalog.pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.prosecdef
order by authenticated_can_execute desc, func;

do $$
declare
    v_total int;
    v_kinds text;
begin
    select count(*), string_agg(distinct kind, ', ')
      into v_total, v_kinds
    from rls_findings;

    raise notice 'RLS invariants: % finding(s)%', v_total,
        case when v_total > 0 then ' [' || v_kinds || ']' else '' end;

    if v_total > 0 and coalesce(current_setting('test.strict', true), '0') = '1' then
        raise exception 'RLS invariants failed: % finding(s) [%]', v_total, v_kinds;
    end if;
end $$;

rollback;
