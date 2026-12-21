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
  and not c.relrowsecurity;

-- ----------------------------------------------------------------------------
-- 2) سياسات مفتوحة على جداول فيها company_id
--    (USING true أو WITH CHECK true = أي مستخدم مسجّل بيشوف كل الشركات)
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
        pg_catalog.btrim(pg_catalog.coalesce(p.qual, '')) = 'true'
     or pg_catalog.btrim(pg_catalog.coalesce(p.with_check, '')) = 'true'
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
            pg_catalog.coalesce(p.qual, '') like '%company_id%'
         or pg_catalog.coalesce(p.with_check, '') like '%company_id%'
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
        from pg_catalog.unnest(pg_catalog.coalesce(p.proconfig, '{}'::text[])) cfg
        where cfg like 'search_path=%'
  );

-- ----------------------------------------------------------------------------
-- التقرير
-- ----------------------------------------------------------------------------
select kind, object, detail
from rls_findings
order by kind, object;

do $$
declare
    v_total int;
    v_kinds text;
begin
    select count(*), pg_catalog.string_agg(distinct kind, ', ')
      into v_total, v_kinds
    from rls_findings;

    raise notice 'RLS invariants: % finding(s)%', v_total,
        case when v_total > 0 then ' [' || v_kinds || ']' else '' end;

    if v_total > 0 and coalesce(current_setting('test.strict', true), '0') = '1' then
        raise exception 'RLS invariants failed: % finding(s) [%]', v_total, v_kinds;
    end if;
end $$;

rollback;
