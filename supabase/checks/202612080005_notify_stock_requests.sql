-- Read-only checks after 202612080005. Nothing here writes.

-- 0) The table this feature hangs on really is the one the app reads.
select c.relname as table_name
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and c.relname in ('custody_stock_requests', 'stock_requests', 'notifications')
 order by c.relname;

-- 1) The trigger is on the table the rep app writes to.
select t.tgname              as trigger_name,
       c.relname             as table_name,
       p.proname             as function_name,
       t.tgenabled           as enabled
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
  join pg_proc p on p.oid = t.tgfoid
 where n.nspname = 'public'
   and not t.tgisinternal
   and c.relname = 'custody_stock_requests';

-- 2) The writer exists and is SECURITY DEFINER.
select p.proname             as function_name,
       p.prosecdef           as security_definer,
       pg_get_function_identity_arguments(p.oid) as arguments
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname = 'notify_stock_request_created';

-- 3) The inbox still has RLS on, and only members can read.
select c.relname             as table_name,
       c.relrowsecurity      as rls_enabled,
       c.relforcerowsecurity as rls_forced
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and c.relname in ('notifications', 'notification_reads')
 order by c.relname;

-- 4) What has landed so far: the newest supply-request notifications for the
--    company, with the per-user read state of the caller.
select n.created_at,
       n.type,
       n.severity,
       n.title,
       n.body,
       n.entity_id,
       (r.user_id is not null) as read_by_me
  from public.notifications n
  left join public.notification_reads r
         on r.notification_id = n.id
        and r.user_id = auth.uid()
 where n.type = 'stock_request'
 order by n.created_at desc
 limit 20;

-- 5) Requests that exist but have no notification row (should be empty after
--    the first insert that happens post-migration).
select s.id, s.company_id, s.status, s.created_at
  from public.custody_stock_requests s
  left join public.notifications n
         on n.dedupe_key = 'stock_request:' || s.id::text
        and n.company_id = s.company_id
 where n.id is null
 order by s.created_at desc
 limit 20;
