-- ============================================================================
-- 202612130070_revoke_public_execute_on_new_function.sql
--
-- The event trigger that revokes EXECUTE from PUBLIC on every function created
-- in public, plus its function. Both already exist on production (dumped from
-- the catalog on 2026-12-13, evtenabled = 'O'); this file records them in the
-- repository so a fresh install or a restore ends up with the same protection.
--
-- Only this event trigger is recorded here. The other seven event triggers on
-- production (ensure_rls, issue_graphql_placeholder, issue_pg_cron_access,
-- issue_pg_graphql_access, issue_pg_net_access, pgrst_ddl_watch,
-- pgrst_drop_watch) belong to the Supabase platform and are left alone.
-- ============================================================================

-- The function first: the trigger cannot be created before it exists.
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
      execute format('revoke execute on function %s from public', r.object_identity);
    exception when others then
      null;
    end;
  end loop;
end;
$function$;

-- Then the trigger. drop first so re-running the file is safe.
drop event trigger if exists revoke_public_execute_on_new_function;

CREATE EVENT TRIGGER revoke_public_execute_on_new_function ON ddl_command_end WHEN TAG IN ('CREATE FUNCTION') EXECUTE FUNCTION revoke_public_execute_on_new_function();
