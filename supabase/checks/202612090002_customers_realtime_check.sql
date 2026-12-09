-- Read-only check for 202612090002_customers_realtime.sql
-- Expect: public.customers in the list (alongside notifications).
select tablename
  from pg_publication_tables
 where pubname = 'supabase_realtime'
   and schemaname = 'public'
 order by tablename;
