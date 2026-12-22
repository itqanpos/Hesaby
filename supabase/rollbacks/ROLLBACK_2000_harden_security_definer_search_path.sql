-- ============================================================================
-- Rollback : ROLLBACK_2000_harden_security_definer_search_path.sql
-- بيرجّع الحالة زي ما كانت: بيشيل search_path اللي حطيناه **بس** (اللي قيمته
-- بالحرف `public, extensions, pg_temp`)، وبيشيل security_invoker من الـviews.
-- أي دالة كانت عندها search_path قبل الميجريشن مش بتتلمس.
-- ============================================================================

begin;

do $$
declare
  r     record;
  v_cnt int := 0;
begin
  for r in
    select n.nspname as schema_name,
           p.proname as func_name,
           pg_get_function_identity_arguments(p.oid) as func_args
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prosecdef
       and exists (
         select 1
           from unnest(coalesce(p.proconfig, '{}'::text[])) as cfg
          where cfg = 'search_path=public, extensions, pg_temp'
       )
     order by p.proname
  loop
    execute format('alter function %I.%I(%s) reset search_path',
                   r.schema_name, r.func_name, r.func_args);
    v_cnt := v_cnt + 1;
  end loop;
  raise notice 'search_path reset on % function(s)', v_cnt;
end $$;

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
       and coalesce(array_to_string(c.reloptions, ','), '') like '%security_invoker%'
     order by c.relname
  loop
    execute format('alter view public.%I reset (security_invoker)', r.view_name);
    v_cnt := v_cnt + 1;
  end loop;
  raise notice 'security_invoker removed from % view(s)', v_cnt;
end $$;

commit;
