-- Read-only checks after 202612080001. Nothing here writes.

-- 1) Both tables exist, with RLS on.
select c.relname                       as table_name,
       c.relrowsecurity                as rls_enabled,
       c.relforcerowsecurity           as rls_forced
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and c.relname in ('notifications', 'notification_reads')
 order by c.relname;

-- 2) The dedupe index is there and partial.
select indexname, indexdef
  from pg_indexes
 where schemaname = 'public'
   and tablename = 'notifications'
 order by indexname;

-- 3) The trigger on inventory_balances is attached.
select t.tgname                        as trigger_name,
       pg_get_triggerdef(t.oid)        as definition,
       p.proname                       as function_name
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_proc  p on p.oid = t.tgfoid
 where c.relname = 'inventory_balances'
   and not t.tgisinternal;

-- 4) The six functions exist with the expected signatures.
select p.oid::regprocedure::text       as signature,
       p.prosecdef                     as security_definer,
       p.proacl                        as acl
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in (
     'notify_company',
     'notify_stock_threshold',
     'generate_company_alerts',
     'my_notifications',
     'my_unread_notification_count',
     'mark_notification_read',
     'mark_all_notifications_read'
   )
 order by p.proname;

-- 5) notify_company must NOT be executable by clients (expect no
--    'authenticated=' / 'anon=' entries with X in proacl).
select p.oid::regprocedure::text       as signature,
       has_function_privilege('authenticated',
         p.oid, 'execute')             as authenticated_can_execute,
       has_function_privilege('anon',
         p.oid, 'execute')             as anon_can_execute
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname = 'notify_company';

-- 6) Policies on both tables.
select schemaname, tablename, policyname, cmd, roles
  from pg_policies
 where schemaname = 'public'
   and tablename in ('notifications', 'notification_reads')
 order by tablename, policyname;

-- 7) Current contents (expect zeros right after the migration).
select (select count(*) from public.notifications)      as notifications,
       (select count(*) from public.notification_reads) as notification_reads;
