-- ============================================================================
-- 202612100001_push_badge_count.sql
--
-- Purpose : Give send-push the unread count it puts on the phone's app icon,
--           so the badge updates while the app is closed.
--
-- Why a twin of my_unread_notification_count instead of reusing it:
--   that one reads auth.uid(), and the edge function calls with the service
--   role, which has no user. Same WHERE clause, one explicit p_user_id.
--
-- Called by: supabase/functions/send-push (service role only). Never by a
--            client: a signed-in user can already ask my_unread_notification_count
--            about themselves, and nobody should be able to ask about anyone else.
--
-- Safe to re-run: create or replace, and the self-test writes nothing.
-- ============================================================================


create or replace function public.push_badge_count(
  p_user_id    uuid,
  p_company_id uuid default null
)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select count(*)::integer
    from public.notifications n
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = p_user_id)
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = p_user_id
     );
$$;

comment on function public.push_badge_count(uuid, uuid) is
  'Unread notifications for one user, the number send-push puts on the app icon badge. Service role only.';

revoke all on function public.push_badge_count(uuid, uuid) from public;
revoke all on function public.push_badge_count(uuid, uuid) from anon;
revoke all on function public.push_badge_count(uuid, uuid) from authenticated;
grant execute on function public.push_badge_count(uuid, uuid) to service_role;


-- ----------------------------------------------------------------------------
-- Self-test: the function must agree with the same query written by hand.
-- ----------------------------------------------------------------------------
do $$
declare
  v_user     uuid := gen_random_uuid();
  v_expected integer;
  v_actual   integer;
begin
  if to_regprocedure('public.push_badge_count(uuid,uuid)') is null then
    raise exception 'push_badge_count was not created';
  end if;

  select count(*)::integer
    into v_expected
    from public.notifications n
   where (n.user_id is null or n.user_id = v_user)
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = v_user
     );

  select public.push_badge_count(v_user, null) into v_actual;

  if v_actual is distinct from v_expected then
    raise exception 'push_badge_count returned %, expected %', v_actual, v_expected;
  end if;

  raise notice 'OK: push_badge_count is installed (sanity count = %)', v_actual;
end $$;
