-- ============================================================================
-- Migration : 202612090002_customers_realtime.sql
-- Purpose   : Let the clients follow customers.balance live.
--
--   customers.balance is the one denormalised column that every money movement
--   lands in (a confirmed sale, a return, a payment, a manual adjustment), and
--   its triggers already keep it in step. What was missing is the push: without
--   the table in the Realtime publication, an open POS, an open rep-app screen
--   and the customers page only saw a new balance after a reload.
--
--   Adding public.customers to supabase_realtime is what makes the number move
--   while the cashier, the rep and the owner are looking at it.
--
--   Safe to run more than once: membership is checked before it is added.
--   No data change, no schema change — publication only.
-- ============================================================================

begin;

do $$
begin
  if exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'customers'
  ) then
    raise notice 'customers already in supabase_realtime';
  else
    execute 'alter publication supabase_realtime add table public.customers';
    raise notice 'customers added to supabase_realtime';
  end if;
end
$$;

commit;

-- ============================================================================
-- End of migration
-- ============================================================================
