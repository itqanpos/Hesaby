-- ============================================================================
-- Migration : 202612090001_notifications_user_targeted.sql
-- Purpose   : Notifications addressed to one person, and the rep's own alert
--             when an admin approves or rejects a stock request.
--
--   The company inbox from 202612080001 and the supply-request trigger from
--   202612080005 are company-scoped: public.notifications had no user column,
--   so nothing could be addressed to a single rep, and a rep only learned that
--   their request was approved by reopening عهدتي and reading the list.
--
--   This migration adds:
--     * public.notifications.user_id (nullable): a row with a user is visible
--       to that user only, a row without one stays a company-wide alert.
--     * public.notify_user(...): the only writer of a targeted row, SECURITY
--       DEFINER and not executable by clients, mirroring notify_company.
--     * a trigger on custody_stock_requests that writes the rep's notification
--       on any status change out of pending, addressed to sales_reps.user_id.
--     * the read side updated for the new column: my_notifications,
--       my_unread_notification_count, mark_notification_read and
--       mark_all_notifications_read, plus the SELECT and INSERT policies, so a
--       personal alert never leaks to the rest of the company.
--     * public.notifications added to the supabase_realtime publication, which
--       the app's bell and inbox subscribe to.
--
--   This file was applied to the live project on 2026-12-09 through the SQL
--   editor; it is idempotent and re-running it changes nothing. Verification
--   lives in supabase/checks/202612090001_notifications_user_targeted.sql.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- ب1) عمود user_id: NULL = إشعار الشركة (زي الموجود)، قيمة = إشعار لشخص
-- ----------------------------------------------------------------------------
alter table public.notifications
  add column if not exists user_id uuid references auth.users (id) on delete cascade;

comment on column public.notifications.user_id is
  'لو فيها قيمة: الإشعار موجّه للمستخدم ده بس. لو NULL: إشعار للشركة كلها زي الأصل.';

create index if not exists idx_notifications_user_created
  on public.notifications (user_id, created_at desc)
  where user_id is not null;


-- ----------------------------------------------------------------------------
-- ب2) notify_user: الكاتب الوحيد للإشعار الموجّه
--     نفس منطق notify_company: dedupe_key بيمنع التكرار.
-- ----------------------------------------------------------------------------
create or replace function public.notify_user(
  p_company_id uuid,
  p_user_id    uuid,
  p_type       text,
  p_severity   text,
  p_title      text,
  p_body       text default null,
  p_route      text default null,
  p_entity_id  uuid default null,
  p_dedupe_key text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_id uuid;
begin
  if p_user_id is null then
    return null;
  end if;

  insert into public.notifications (
    company_id, user_id, type, severity, title, body, route, entity_id, dedupe_key
  ) values (
    p_company_id,
    p_user_id,
    p_type,
    coalesce(nullif(trim(p_severity), ''), 'info'),
    p_title,
    p_body,
    p_route,
    p_entity_id,
    p_dedupe_key
  )
  on conflict (company_id, dedupe_key) where dedupe_key is not null do nothing
  returning id into v_id;

  return v_id;   -- NULL معناها: نفس الـdedupe_key موجود بالفعل
end;
$$;

comment on function public.notify_user(uuid, uuid, text, text, text, text, text, uuid, text) is
  'يكتب إشعار موجّه لمستخدم واحد. داخلي: ممنوع على العملاء، بيتنادى من التريجرات والدوال بس.';

revoke all on function public.notify_user(uuid, uuid, text, text, text, text, text, uuid, text) from public;
revoke all on function public.notify_user(uuid, uuid, text, text, text, text, text, uuid, text) from anon;
revoke all on function public.notify_user(uuid, uuid, text, text, text, text, text, uuid, text) from authenticated;


-- ----------------------------------------------------------------------------
-- ب3) trigger اعتماد/رفض طلب التوريد → إشعار للمندوب صاحب الطلب
--     بيقارن status القديم بالجديد، وبيتجاهل أي تغيير لـ pending.
--     أي خطأ جوه التريجر مايفشّلش تحديث الطلب (exception → return new).
-- ----------------------------------------------------------------------------
create or replace function public.notify_stock_request_status()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_company  uuid;
  v_rep_user uuid;
  v_status   text;
  v_items    integer;
  v_title    text;
  v_body     text;
  v_severity text;
  v_notes    text;
  v_key      text;
begin
  if tg_op <> 'UPDATE' then
    return new;
  end if;

  -- مفيش تغيير حقيقي في الحالة
  if new.status is not distinct from old.status then
    return new;
  end if;

  v_company := new.company_id;
  if v_company is null then
    return new;
  end if;

  v_status := lower(btrim(coalesce(new.status, '')));
  if v_status = '' or v_status = 'pending' then
    return new;   -- رجوع لحالة الانتظار مش خبر للمندوب
  end if;

  -- صاحب الطلب: sales_reps.user_id (نفس العمود اللي Hesaby بيقرأه)
  select r.user_id
    into v_rep_user
    from public.sales_reps r
   where r.id = new.sales_rep_id
     and r.company_id = v_company;

  if v_rep_user is null then
    return new;   -- مندوب مش مربوط بمستخدم: مفيش حد نبعتله
  end if;

  v_items := case
               when new.items is null then 0
               when jsonb_typeof(new.items) = 'array' then jsonb_array_length(new.items)
               else 0
             end;

  if v_status in ('approved', 'accepted', 'confirmed', 'fulfilled', 'done') then
    v_title    := 'تم اعتماد طلب التوريد';
    v_severity := 'info';
    v_body     := case
                    when v_items > 0 then 'اتعمد طلبك لـ ' || v_items || ' صنف.'
                    else 'اتعمد طلب التوريد بتاعك.'
                  end;
  elsif v_status in ('rejected', 'declined', 'refused', 'canceled', 'cancelled') then
    v_title    := 'تم رفض طلب التوريد';
    v_severity := 'warning';
    v_body     := case
                    when v_items > 0 then 'طلبك لـ ' || v_items || ' صنف اترفض.'
                    else 'طلب التوريد بتاعك اترفض.'
                  end;
  else
    v_title    := 'تحديث حالة طلب التوريد';
    v_severity := 'info';
    v_body     := 'الحالة الجديدة: ' || new.status;
  end if;

  v_notes := nullif(btrim(coalesce(new.admin_notes, '')), '');
  if v_notes is not null then
    v_body := v_body || ' ملاحظة الإدارة: ' || left(v_notes, 300);
  end if;

  v_key := 'stock_request_status:' || coalesce(new.id::text, '') || ':' || v_status;

  perform public.notify_user(
    p_company_id => v_company,
    p_user_id    => v_rep_user,
    p_type       => 'stock_request_status',
    p_severity   => v_severity,
    p_title      => v_title,
    p_body       => left(v_body, 900),
    p_route      => 'custody',
    p_entity_id  => new.id,
    p_dedupe_key => v_key
  );

  return new;
exception
  when others then
    return new;   -- الإشعار عمره ما يفشّل تحديث الطلب
end;
$$;

comment on function public.notify_stock_request_status() is
  'AFTER UPDATE OF status على custody_stock_requests: يبعت إشعار لصاحب الطلب لما حالته تتغير من pending.';

revoke all on function public.notify_stock_request_status() from public;

do $$
begin
  if to_regclass('public.custody_stock_requests') is null then
    raise notice 'custody_stock_requests مش موجود — التريجر ماترَكّبش';
    return;
  end if;

  execute 'drop trigger if exists trg_notify_stock_request_status on public.custody_stock_requests';
  execute 'create trigger trg_notify_stock_request_status
             after update of status on public.custody_stock_requests
             for each row execute function public.notify_stock_request_status()';
end;
$$;


-- ----------------------------------------------------------------------------
-- ب4) سياسة القراءة: الإشعار الشخصي لصاحبه بس
-- ----------------------------------------------------------------------------
drop policy if exists "notifications_select_company_member" on public.notifications;

create policy "notifications_select_company_member"
on public.notifications
for select
to authenticated
using (
  public.is_company_member(company_id)
  and (user_id is null or user_id = auth.uid())
);

-- قراءة/تعليم مقروء: مايعلّمش إشعار شخصي مش بتاعه
drop policy if exists "notification_reads_insert_own" on public.notification_reads;

create policy "notification_reads_insert_own"
on public.notification_reads
for insert
to authenticated
with check (
  user_id = auth.uid()
  and exists (
    select 1
      from public.notifications n
     where n.id = notification_id
       and public.is_company_member(n.company_id)
       and (n.user_id is null or n.user_id = auth.uid())
  )
);


-- ----------------------------------------------------------------------------
-- ب5) RPCs القراءة: نفس التوقيع ونفس الأعمدة المرجّعة، + فلتر user_id
--     (نفس شكل الرد بالظبط عشان التطبيق الحالي مايتكسرش)
-- ----------------------------------------------------------------------------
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

create or replace function public.my_unread_notification_count(p_company_id uuid default null)
returns integer
language sql
stable
set search_path = public, auth
as $$
  select count(*)::integer
    from public.notifications n
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = auth.uid())
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = auth.uid()
     );
$$;

revoke all on function public.my_unread_notification_count(uuid) from public;
revoke all on function public.my_unread_notification_count(uuid) from anon;
grant execute on function public.my_unread_notification_count(uuid) to authenticated;

create or replace function public.mark_notification_read(p_notification_id uuid)
returns void
language plpgsql
set search_path = public, auth
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.notification_reads (notification_id, user_id)
  select n.id, auth.uid()
    from public.notifications n
   where n.id = p_notification_id
     and public.is_company_member(n.company_id)
     and (n.user_id is null or n.user_id = auth.uid())
  on conflict (notification_id, user_id) do nothing;
end;
$$;

revoke all on function public.mark_notification_read(uuid) from public;
revoke all on function public.mark_notification_read(uuid) from anon;
grant execute on function public.mark_notification_read(uuid) to authenticated;

create or replace function public.mark_all_notifications_read()
returns integer
language plpgsql
set search_path = public, auth
as $$
declare
  v_count integer := 0;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  with inserted as (
    insert into public.notification_reads (notification_id, user_id)
    select n.id, auth.uid()
      from public.notifications n
     where (n.user_id is null or n.user_id = auth.uid())
       and not exists (
         select 1
           from public.notification_reads r
          where r.notification_id = n.id
            and r.user_id = auth.uid()
       )
    on conflict (notification_id, user_id) do nothing
    returning 1
  )
  select count(*)::integer into v_count from inserted;

  return v_count;
end;
$$;

revoke all on function public.mark_all_notifications_read() from public;
revoke all on function public.mark_all_notifications_read() from anon;
grant execute on function public.mark_all_notifications_read() to authenticated;


-- ----------------------------------------------------------------------------
-- ب6) Realtime: notifications جوه الـpublication عشان الجرس يتحدث لوحده
--     (Realtime بيحترم RLS، فكل واحد هيستقبل إشعاراته هو بس)
-- ----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'notifications'
  ) then
    execute 'alter publication supabase_realtime add table public.notifications';
    raise notice 'notifications اتضاف لـ supabase_realtime';
  else
    raise notice 'notifications موجود بالفعل في supabase_realtime';
  end if;
end;
$$;


-- ----------------------------------------------------------------------------
-- ب7) تحديث كاش PostgREST عشان الدوال الجديدة تبان فوراً
-- ----------------------------------------------------------------------------
notify pgrst, 'reload schema';


-- ════════════════════════════════════════════════════════════════════════════
