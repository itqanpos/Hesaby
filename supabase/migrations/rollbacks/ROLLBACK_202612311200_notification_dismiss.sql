-- ============================================================================
-- ROLLBACK_202612311200_notification_dismiss.sql
--
-- بيرجّع my_notifications لنسختها اللي قبل المسح (من غير فلتر dismissed_at)
-- وبيشيل الدالتين والعمود. لو حصل مسح لإشعارات، الصفوف بتضيع مع العمود.
-- ============================================================================

begin;

drop function if exists public.dismiss_all_notifications();
drop function if exists public.dismiss_notification(uuid);

create or replace function public.my_notifications(
  p_company_id  uuid default null,
  p_limit       integer default 50,
  p_only_unread boolean default false
)
returns table (
  id         uuid,
  company_id uuid,
  type       text,
  severity   text,
  title      text,
  body       text,
  route      text,
  entity_id  uuid,
  created_at timestamptz,
  is_read    boolean
)
language sql
stable
set search_path = public, auth
as $$
  select n.id,
         n.company_id,
         n.type,
         n.severity,
         n.title,
         n.body,
         n.route,
         n.entity_id,
         n.created_at,
         (r.notification_id is not null) as is_read
    from public.notifications n
    left join public.notification_reads r
      on r.notification_id = n.id
     and r.user_id = auth.uid()
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = auth.uid())
     and (p_only_unread is not true or r.notification_id is null)
   order by n.created_at desc
   limit least(greatest(coalesce(p_limit, 50), 1), 200);
$$;

revoke all on function public.my_notifications(uuid, integer, boolean) from public;
revoke all on function public.my_notifications(uuid, integer, boolean) from anon;
grant execute on function public.my_notifications(uuid, integer, boolean) to authenticated;

alter table public.notification_reads
  drop column if exists dismissed_at;

commit;
