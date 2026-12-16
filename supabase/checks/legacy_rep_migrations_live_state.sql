-- ============================================================================
-- Check     : legacy_rep_migrations_live_state.sql
-- Purpose   : قبل حذف ملفات الميجريشن القديمة من hesabi_sales_rep
--             (05_collections.sql · 06_rep_offline_writes.sql ·
--              07_rep_pos_catalogue_no_custody.sql) لازم نتأكد إن كل أوبجكت
--             فيهم موجود على اللايف وبنفس التعريف.
--
--             المقارنة ميكانيكية: بنحسب md5 لجسم الدالة بعد شيل كل المسافات،
--             ونفس الحساب اتعمل على الملفات في الريبو. لو الـmd5 زي ما هو،
--             يبقى اللي في الملف هو اللي شغال فعلاً.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f legacy_rep_migrations_live_state.sql
--
-- read-only بالكامل: مفيش أي كتابة.
-- ============================================================================

\pset pager off

-- 1) الدوال: وجود + توقيع + بصمة الجسم -------------------------------------
select p.proname as object,
       pg_get_function_identity_arguments(p.oid) as args,
       md5(regexp_replace(
             case when position('$function$' in pg_get_functiondef(p.oid)) > 0
                  then split_part(pg_get_functiondef(p.oid), '$function$', 2)
                  else split_part(pg_get_functiondef(p.oid), '$$', 2)
             end, '\s+', '', 'g')) as body_md5
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in (
     'get_rep_collections',
     'get_customer_unpaid_invoices',
     'create_rep_customer_payment',
     'set_client_uuid_from_context',
     'create_rep_customer',
     'create_rep_customer_inner',
     'create_rep_visit',
     'create_rep_visit_inner',
     'get_rep_pos_catalogue',
     'rep_pos_catalogue_source'
   )
 order by 1, 2;

-- 2) أعمدة client_uuid + sales_rep_id --------------------------------------
select table_name || '.' || column_name as object, data_type
  from information_schema.columns
 where table_schema = 'public'
   and (column_name = 'client_uuid'
        or (table_name = 'customer_payments' and column_name = 'sales_rep_id'))
 order by 1;

-- 3) الفهارس ---------------------------------------------------------------
select indexname as object, indexdef
  from pg_indexes
 where schemaname = 'public'
   and indexname in (
     'idx_customer_payments_sales_rep',
     'idx_offline_review_items_open',
     'uniq_customers_company_client_uuid',
     'uniq_shifts_company_client_uuid',
     'uniq_sales_rep_visits_company_client_uuid',
     'uniq_custody_stock_requests_company_client_uuid'
   )
 order by 1;

-- 4) التريجرات --------------------------------------------------------------
select t.tgname as object, c.relname as on_table, pg_get_triggerdef(t.oid) as definition
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and not t.tgisinternal
   and t.tgname = 'set_client_uuid_before_insert'
 order by 2;

-- 5) الجدول + السياسة + المنح ----------------------------------------------
select 'table offline_review_items' as object,
       case when to_regclass('public.offline_review_items') is null
            then 'MISSING' else 'exists' end as state
union all
select 'policy offline_review_items_select_members',
       case when exists (
              select 1 from pg_policies
               where schemaname = 'public'
                 and tablename = 'offline_review_items'
                 and policyname = 'offline_review_items_select_members')
            then 'exists' else 'MISSING' end
union all
select 'grant select offline_review_items to authenticated',
       case when has_table_privilege('authenticated', 'public.offline_review_items', 'SELECT')
            then 'exists' else 'MISSING' end;

-- 6) ملخص: أي أوبجكت ناقص من اللي فوق --------------------------------------
select count(*) as missing_functions
  from (values
    ('get_rep_collections'), ('get_customer_unpaid_invoices'),
    ('create_rep_customer_payment'), ('set_client_uuid_from_context'),
    ('create_rep_customer'), ('create_rep_customer_inner'),
    ('create_rep_visit'), ('create_rep_visit_inner'),
    ('get_rep_pos_catalogue'), ('rep_pos_catalogue_source')
  ) v(name)
 where to_regprocedure('public.' || v.name) is null
   and not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                    where n.nspname = 'public' and p.proname = v.name);
