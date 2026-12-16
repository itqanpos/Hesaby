-- 031: مركز الطلبات — إشعارات المنصة لكل موظف، وطلب تجديد واضح
--
-- ما يفعله:
--   1) يضيف kind / entity_id / entity_table على admin_notifications (كلها nullable).
--   2) ينشئ admin_notification_reads: حالة «مقروء» لكل موظف لوحده بدل العلم العام.
--   3) يصلّح trigger_new_support_ticket: يسجّل الإشعار مباشرة بدل ما يعدّي على
--      create_admin_notification المحمية بـnotifications.send (اللي كان بيطرد أي
--      عميل بيحاول يفتح تذكرة من 023)، ويميّز طلب التجديد، ويصحّح action_url.
--   4) يضيف تريجر للدفعات المعلّقة (subscription_payments.status = 'pending').
--   5) يربط الإشعارات القديمة بتذاكرها ويعمل backfill للتذاكر اللي ملهاش إشعار.
--   6) admin_requests_feed(p_limit): القائمة الموحّدة (فحص is_admin، نفس سياسات
--      admin_notifications)، مع الباقة والسعر للتجديد
--      (يقرأ plan_id من التذكرة لو موجود — يعني 030 لما تشتغل بتستفيد تلقائيًا).
--   7) admin_notification_mark_read / _mark_all_read.
--
-- آمن للتشغيل أكثر من مرة: كل إنشاء IF NOT EXISTS أو CREATE OR REPLACE، والـbackfill
-- مش بيكرّر صف موجود. لا يحذف أي بيانات.

begin;

alter table public.admin_notifications
  add column if not exists kind text,
  add column if not exists entity_id uuid,
  add column if not exists entity_table text;

create table if not exists public.admin_notification_reads (
  notification_id uuid not null references public.admin_notifications(id) on delete cascade,
  user_id         uuid not null references auth.users(id) on delete cascade,
  read_at         timestamptz not null default now(),
  primary key (notification_id, user_id)
);

create index if not exists admin_notification_reads_user_idx
  on public.admin_notification_reads (user_id);

alter table public.admin_notification_reads enable row level security;

drop policy if exists admin_notification_reads_select on public.admin_notification_reads;
create policy admin_notification_reads_select on public.admin_notification_reads
  for select to authenticated
  using (user_id = auth.uid() and public.is_admin());

drop policy if exists admin_notification_reads_insert on public.admin_notification_reads;
create policy admin_notification_reads_insert on public.admin_notification_reads
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_admin());

revoke all on public.admin_notification_reads from anon;
grant select, insert on public.admin_notification_reads to authenticated;

create or replace function public.trigger_new_support_ticket()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_company text;
  v_kind    text := 'support';
  v_title   text;
  v_message text;
  v_row     jsonb := to_jsonb(new);
begin
  select name into v_company from public.companies where id = new.company_id;

  if nullif(v_row->>'plan_id', '') is not null or new.subject ilike '%تجديد%' then
    v_kind := 'renewal';
  end if;

  if v_kind = 'renewal' then
    v_title   := 'طلب تجديد اشتراك';
    v_message := 'شركة ' || coalesce(v_company, 'غير معروفة') || ' طلبت تجديد الاشتراك — ' || new.subject;
  else
    v_title   := 'تذكرة دعم جديدة';
    v_message := 'شركة ' || coalesce(v_company, 'غير معروفة') || ' أرسلت تذكرة: ' || new.subject;
  end if;

  insert into public.admin_notifications (title, message, type, kind, entity_id, entity_table, action_url)
  values (v_title, v_message, v_kind, v_kind, new.id, 'support_tickets', '/support?ticket=' || new.id::text);

  return new;
end;
$fn$;

drop trigger if exists trg_new_support_ticket on public.support_tickets;
create trigger trg_new_support_ticket
  after insert on public.support_tickets
  for each row execute function public.trigger_new_support_ticket();

create or replace function public.trigger_new_subscription_payment()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_company text;
  v_plan    text;
  v_message text;
begin
  if new.status is distinct from 'pending' then
    return new;
  end if;

  select name into v_company from public.companies where id = new.company_id;
  select label into v_plan from public.subscription_plans where id = new.plan_id;

  v_message := 'شركة ' || coalesce(v_company, 'غير معروفة') || ' بدأت دفع تجديد'
            || coalesce(' — ' || v_plan, '')
            || ' · ' || to_char(new.amount, 'FM999999990.##') || ' ج.م';

  insert into public.admin_notifications (title, message, type, kind, entity_id, entity_table, action_url)
  values ('دفعة بانتظار التحقق', v_message, 'payment', 'payment', new.id, 'subscription_payments', '/subscriptions');

  return new;
end;
$fn$;

drop trigger if exists trg_new_subscription_payment on public.subscription_payments;
create trigger trg_new_subscription_payment
  after insert on public.subscription_payments
  for each row execute function public.trigger_new_subscription_payment();

update public.admin_notifications n
   set entity_id    = t.id,
       entity_table = 'support_tickets',
       kind         = coalesce(n.kind, 'support'),
       action_url   = '/support?ticket=' || t.id::text
  from public.support_tickets t
 where n.entity_id is null
   and n.message ilike '%' || t.subject || '%';

insert into public.admin_notifications
  (title, message, type, kind, entity_id, entity_table, action_url, created_at)
select case when t.subject ilike '%تجديد%' then 'طلب تجديد اشتراك' else 'تذكرة دعم جديدة' end,
       case when t.subject ilike '%تجديد%'
            then 'شركة ' || coalesce(c.name, 'غير معروفة') || ' طلبت تجديد الاشتراك — ' || t.subject
            else 'شركة ' || coalesce(c.name, 'غير معروفة') || ' أرسلت تذكرة: ' || t.subject
       end,
       case when t.subject ilike '%تجديد%' then 'renewal' else 'support' end,
       case when t.subject ilike '%تجديد%' then 'renewal' else 'support' end,
       t.id,
       'support_tickets',
       '/support?ticket=' || t.id::text,
       coalesce(t.created_at, now())
  from public.support_tickets t
  left join public.companies c on c.id = t.company_id
 where not exists (
   select 1 from public.admin_notifications n where n.entity_id = t.id and n.entity_table = 'support_tickets'
 );

create or replace function public.admin_requests_feed(p_limit integer default 60)
returns table (
  id             uuid,
  kind           text,
  title          text,
  message        text,
  route          text,
  created_at     timestamptz,
  is_read        boolean,
  company_name   text,
  customer_name  text,
  subject        text,
  status         text,
  plan_label     text,
  plan_price     numeric,
  plan_cycle     text,
  amount         numeric
)
language plpgsql
security definer
set search_path to 'public', 'auth'
as $fn$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit, 60), 200));
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  return query
  select n.id,
         coalesce(n.kind, n.type, 'support'),
         n.title,
         n.message,
         coalesce(n.action_url, '/requests'),
         n.created_at,
         coalesce(n.is_read, false)
           or exists (
                select 1 from public.admin_notification_reads r
                 where r.notification_id = n.id and r.user_id = auth.uid()
              ),
         coalesce(c.name, cp.name),
         p.full_name,
         t.subject,
         t.status,
         coalesce(sp.label, spp.label),
         coalesce(sp.price, spp.price),
         coalesce(sp.billing_cycle, spp.billing_cycle),
         pay.amount
    from public.admin_notifications n
    left join public.support_tickets t
           on n.entity_table = 'support_tickets' and t.id = n.entity_id
    left join public.companies c on c.id = t.company_id
    left join public.profiles p on p.user_id = t.user_id
    left join public.subscription_plans sp
           on sp.id = nullif(to_jsonb(t)->>'plan_id', '')::uuid
    left join public.subscription_payments pay
           on n.entity_table = 'subscription_payments' and pay.id = n.entity_id
    left join public.companies cp on cp.id = pay.company_id
    left join public.subscription_plans spp on spp.id = pay.plan_id
   order by n.created_at desc
   limit v_limit;
end;
$fn$;

create or replace function public.admin_notification_mark_read(p_ids uuid[])
returns integer
language plpgsql
security definer
set search_path to 'public', 'auth'
as $fn$
declare
  v_count integer;
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  insert into public.admin_notification_reads (notification_id, user_id)
  select x, auth.uid() from unnest(coalesce(p_ids, '{}'::uuid[])) as x
  on conflict (notification_id, user_id) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$fn$;

create or replace function public.admin_notification_mark_all_read()
returns integer
language plpgsql
security definer
set search_path to 'public', 'auth'
as $fn$
declare
  v_count integer;
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  insert into public.admin_notification_reads (notification_id, user_id)
  select n.id, auth.uid()
    from public.admin_notifications n
   where not exists (
     select 1 from public.admin_notification_reads r
      where r.notification_id = n.id and r.user_id = auth.uid()
   )
  on conflict (notification_id, user_id) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$fn$;

revoke all on function public.admin_requests_feed(integer) from public, anon;
revoke all on function public.admin_notification_mark_read(uuid[]) from public, anon;
revoke all on function public.admin_notification_mark_all_read() from public, anon;

grant execute on function public.admin_requests_feed(integer) to authenticated, service_role;
grant execute on function public.admin_notification_mark_read(uuid[]) to authenticated, service_role;
grant execute on function public.admin_notification_mark_all_read() to authenticated, service_role;

commit;
