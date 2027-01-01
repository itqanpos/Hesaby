-- ============================================================================
-- 202612311200_notification_dismiss.sql
--
-- «مسح» الإشعار من صندوق المستخدم.
--
-- الإشعار صف مشترك على مستوى الشركة: كل الموظفين بيشوفوا نفس الصف، وis_read
-- بتاعة كل واحد على حدة في notification_reads. فالمسح ماينفعش يمسح الصف من
-- notifications — ده كان هيمسحه من عند باقي الموظفين كمان.
--
-- الحل: عمود dismissed_at على notification_reads (حالة المستخدم نفسه)،
-- وmy_notifications بتستثني الصفوف اللي المستخدم مسحها.
--
-- العدّاد my_unread_notification_count مش محتاج تعديل: المسح بيكتب صف في
-- notification_reads، والعدّاد بيعد الإشعارات اللي ملهاش صف خالص — فالممسوح
-- بيخرج من العدّاد تلقائيًا.
--
-- الأمان: الدالتين security definer لأن notification_reads عليها سياسة
-- insert وdelete للمستخدم، لكن مفيش سياسة update، و`on conflict do update`
-- بيحتاجها. العضوية بتتأكد جوه الدالة، وuser_id من auth.uid() بس.
--
-- idempotent: add column if not exists + create or replace + grants متكررة.
-- ============================================================================

begin;

alter table public.notification_reads
  add column if not exists dismissed_at timestamptz;

comment on column public.notification_reads.dismissed_at is
  'وقت ما المستخدم مسح الإشعار من صندوقه. الصفوف اللي عندها dismissed_at مش بتظهر في my_notifications.';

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
     and r.dismissed_at is null
     and (p_only_unread is not true or r.notification_id is null)
   order by n.created_at desc
   limit least(greatest(coalesce(p_limit, 50), 1), 200);
$$;

revoke all on function public.my_notifications(uuid, integer, boolean) from public;
revoke all on function public.my_notifications(uuid, integer, boolean) from anon;
grant execute on function public.my_notifications(uuid, integer, boolean) to authenticated;

create or replace function public.dismiss_notification(p_notification_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.notification_reads (notification_id, user_id, dismissed_at)
  select n.id, v_uid, now()
    from public.notifications n
   where n.id = p_notification_id
     and public.is_company_member(n.company_id)
     and (n.user_id is null or n.user_id = v_uid)
  on conflict (notification_id, user_id)
  do update set dismissed_at = now();
end;
$$;

revoke all on function public.dismiss_notification(uuid) from public;
revoke all on function public.dismiss_notification(uuid) from anon;
grant execute on function public.dismiss_notification(uuid) to authenticated;

create or replace function public.dismiss_all_notifications()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid   uuid := auth.uid();
  v_count integer := 0;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  with written as (
    insert into public.notification_reads (notification_id, user_id, dismissed_at)
    select n.id, v_uid, now()
      from public.notifications n
     where (n.user_id is null or n.user_id = v_uid)
       and public.is_company_member(n.company_id)
       and not exists (
         select 1
           from public.notification_reads r
          where r.notification_id = n.id
            and r.user_id = v_uid
            and r.dismissed_at is not null
       )
    on conflict (notification_id, user_id)
    do update set dismissed_at = now()
    returning 1
  )
  select count(*)::integer into v_count from written;

  return v_count;
end;
$$;

revoke all on function public.dismiss_all_notifications() from public;
revoke all on function public.dismiss_all_notifications() from anon;
grant execute on function public.dismiss_all_notifications() to authenticated;

commit;
