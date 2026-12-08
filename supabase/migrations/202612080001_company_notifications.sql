-- ============================================================================
-- Migration : 202612080001_company_notifications.sql
-- Purpose   : Tenant-level notifications for the main Hesabi app.
--
--   Until now the only notification inbox in the product lived inside the
--   platform-admin panel (`admin_notifications` + its bell). A company account
--   (the owner, an admin, a cashier) had no inbox at all, so nothing in the app
--   ever told them "this product ran out" or "the subscription ends in three
--   days".
--
--   This migration adds:
--     * public.notifications       — one row per alert, scoped to a company.
--     * public.notification_reads  — per-user read state, so two admins in the
--                                    same company do not share "read".
--     * public.notify_company(...) — the single writer used by the trigger and
--                                    by generate_company_alerts. Internal: not
--                                    executable by clients.
--     * an AFTER trigger on inventory_balances that raises a low-stock /
--      out-of-stock alert the moment a balance crosses the product's minimum.
--     * public.generate_company_alerts(uuid) — recomputes the standing alerts
--       (low stock, unpaid invoices, subscription about to end) idempotently.
--       The app calls it when the inbox opens.
--     * read RPCs: my_notifications, my_unread_notification_count,
--       mark_notification_read, mark_all_notifications_read.
--
-- Security  : RLS on both tables. Clients can only SELECT notifications of
--             companies they belong to, and can only touch their own read
--             rows. Rows are written exclusively by SECURITY DEFINER functions,
--             so a client cannot forge an alert.
-- Idempotency: every generated alert carries a dedupe_key; a partial unique
--             index keeps one row per key per company, so re-running the
--             generator on every page open never duplicates anything.
-- ============================================================================


-- ============================================================================
-- 1) Tables
-- ============================================================================

create table if not exists public.notifications (
  id          uuid          primary key default gen_random_uuid(),
  company_id  uuid          not null
                            references public.companies (id)
                            on delete cascade,
  type        text          not null,
  severity    text          not null default 'info',
  title       text          not null,
  body        text,
  route       text,
  entity_id   uuid,
  dedupe_key  text,
  created_at  timestamptz   not null default now(),

  constraint notifications_type_length
    check (char_length(trim(type)) between 1 and 64),
  constraint notifications_severity_valid
    check (severity in ('info', 'warning', 'critical')),
  constraint notifications_title_length
    check (char_length(trim(title)) between 1 and 200),
  constraint notifications_body_length
    check (body is null or char_length(body) <= 1000),
  constraint notifications_route_length
    check (route is null or char_length(route) <= 200),
  constraint notifications_dedupe_key_length
    check (dedupe_key is null or char_length(dedupe_key) <= 200)
);

comment on table public.notifications is
  'In-app notifications for a company account. Written only by SECURITY DEFINER functions; clients read through my_notifications().';
comment on column public.notifications.type is
  'Alert kind: low_stock, out_of_stock, unpaid_sales, subscription_expiring, or any future kind.';
comment on column public.notifications.severity is
  'info, warning or critical. Drives the colour and the icon in the inbox.';
comment on column public.notifications.route is
  'App route name to open when the notification is tapped (inventory, sales, subscription, ...).';
comment on column public.notifications.entity_id is
  'Optional row the notification is about (a product, a sale, ...).';
comment on column public.notifications.dedupe_key is
  'Idempotency key. A company can hold at most one notification per key, so a generator run cannot duplicate an alert.';

create index if not exists idx_notifications_company_created
  on public.notifications (company_id, created_at desc);

create unique index if not exists notifications_company_dedupe_unique
  on public.notifications (company_id, dedupe_key)
  where dedupe_key is not null;

create table if not exists public.notification_reads (
  notification_id uuid        not null
                              references public.notifications (id)
                              on delete cascade,
  user_id         uuid        not null
                              references auth.users (id)
                              on delete cascade,
  read_at         timestamptz not null default now(),

  primary key (notification_id, user_id)
);

comment on table public.notification_reads is
  'Per-user read state of a notification. A company-wide alert is read independently by each member.';

create index if not exists idx_notification_reads_user
  on public.notification_reads (user_id);


-- ============================================================================
-- 2) Row level security
-- ============================================================================

alter table public.notifications enable row level security;
alter table public.notification_reads enable row level security;

-- Notifications: members read their company's alerts. There is deliberately no
-- insert/update/delete policy — clients write nothing here.
drop policy if exists "notifications_select_company_member" on public.notifications;

create policy "notifications_select_company_member"
on public.notifications
for select
to authenticated
using (public.is_company_member(company_id));

-- Read state: a user only ever sees and changes their own rows, and only for a
-- notification of a company they belong to.
drop policy if exists "notification_reads_select_own" on public.notification_reads;

create policy "notification_reads_select_own"
on public.notification_reads
for select
to authenticated
using (user_id = auth.uid());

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
  )
);

drop policy if exists "notification_reads_delete_own" on public.notification_reads;

create policy "notification_reads_delete_own"
on public.notification_reads
for delete
to authenticated
using (user_id = auth.uid());

grant select on public.notifications to authenticated;
grant select, insert, delete on public.notification_reads to authenticated;


-- ============================================================================
-- 3) The single writer
-- ============================================================================

create or replace function public.notify_company(
  p_company_id uuid,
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
  insert into public.notifications (
    company_id, type, severity, title, body, route, entity_id, dedupe_key
  ) values (
    p_company_id,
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

  -- NULL means "already there": the dedupe key was used before.
  return v_id;
end;
$$;

comment on function public.notify_company(uuid, text, text, text, text, text, uuid, text) is
  'Inserts one company notification, ignoring a repeat of the same dedupe_key. Returns the new id, or NULL when the alert already existed. Internal: not executable by clients.';

revoke all on function public.notify_company(uuid, text, text, text, text, text, uuid, text) from public;
revoke all on function public.notify_company(uuid, text, text, text, text, text, uuid, text) from anon;
revoke all on function public.notify_company(uuid, text, text, text, text, text, uuid, text) from authenticated;


-- ============================================================================
-- 4) Low-stock / out-of-stock trigger
-- ============================================================================

create or replace function public.notify_stock_threshold()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_name    text;
  v_min     numeric(15,4);
  v_qty     numeric(15,4) := new.quantity_on_hand;
  v_key     text;
begin
  select p.name, p.min_stock
    into v_name, v_min
    from public.products p
   where p.id = new.product_id;

  -- No minimum configured: nothing to warn about.
  if v_min is null or v_min <= 0 then
    return new;
  end if;

  if v_qty > v_min then
    return new;
  end if;

  -- Fire on the crossing only, not on every movement that stays below the
  -- minimum. An UPDATE from 2 to 0 crosses from "low" into "empty" and must
  -- still raise the stronger alert, so the check looks at what the balance was,
  -- not only at whether it was already under the minimum.
  if tg_op = 'UPDATE' then
    if v_qty <= 0 then
      if old.quantity_on_hand <= 0 then
        return new;
      end if;
    elsif old.quantity_on_hand <= v_min then
      return new;
    end if;
  end if;

  if v_qty <= 0 then
    v_key := 'out_of_stock:' || new.product_id::text || ':' || to_char(current_date, 'YYYY-MM-DD');
    perform public.notify_company(
      new.company_id,
      'out_of_stock',
      'critical',
      'نفد من المخزون: ' || coalesce(v_name, 'صنف'),
      'الرصيد صفر — الحد الأدنى ' || to_char(v_min, 'FM999,999,990.####'),
      'inventory',
      new.product_id,
      v_key
    );
  else
    v_key := 'low_stock:' || new.product_id::text || ':' || to_char(current_date, 'YYYY-MM-DD');
    perform public.notify_company(
      new.company_id,
      'low_stock',
      'warning',
      'مخزون منخفض: ' || coalesce(v_name, 'صنف'),
      'المتبقي ' || to_char(v_qty, 'FM999,999,990.####') ||
        ' — الحد الأدنى ' || to_char(v_min, 'FM999,999,990.####'),
      'inventory',
      new.product_id,
      v_key
    );
  end if;

  return new;
exception
  when others then
    -- A notification must never fail the stock movement that caused it.
    return new;
end;
$$;

comment on function public.notify_stock_threshold() is
  'Raises a low-stock or out-of-stock notification when a balance crosses the product minimum. Swallows its own errors so stock writes are never blocked.';

revoke all on function public.notify_stock_threshold() from public;

drop trigger if exists notify_stock_threshold on public.inventory_balances;

create trigger notify_stock_threshold
after insert or update of quantity_on_hand
on public.inventory_balances
for each row
execute function public.notify_stock_threshold();


-- ============================================================================
-- 5) Standing alerts (recomputed, idempotent)
-- ============================================================================

create or replace function public.generate_company_alerts(p_company_id uuid)
returns integer
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_created   integer := 0;
  v_id        uuid;
  v_key       text;
  v_today     text := to_char(current_date, 'YYYY-MM-DD');
  v_count     integer := 0;
  v_amount    numeric(15,4) := 0;
  v_name      text;
  v_until     timestamptz;
  v_lifetime  boolean := false;
  r           record;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  if not public.is_company_member(p_company_id) then
    raise exception 'Only a company member can refresh its notifications'
      using errcode = '42501';
  end if;

  -- (a) Products at or below their minimum, summed over every branch.
  for r in
    select p.id,
           p.name,
           p.min_stock,
           coalesce(sum(b.quantity_on_hand), 0) as qty
      from public.products p
      left join public.inventory_balances b
        on b.product_id = p.id
       and b.company_id = p.company_id
     where p.company_id = p_company_id
       and p.is_active = true
       and coalesce(p.min_stock, 0) > 0
     group by p.id, p.name, p.min_stock
    having coalesce(sum(b.quantity_on_hand), 0) <= p.min_stock
     order by coalesce(sum(b.quantity_on_hand), 0) asc
     limit 100
  loop
    if r.qty <= 0 then
      v_key := 'out_of_stock:' || r.id::text || ':' || v_today;
      v_id := public.notify_company(
        p_company_id,
        'out_of_stock',
        'critical',
        'نفد من المخزون: ' || r.name,
        'الرصيد صفر — الحد الأدنى ' || to_char(r.min_stock, 'FM999,999,990.####'),
        'inventory',
        r.id,
        v_key
      );
    else
      v_key := 'low_stock:' || r.id::text || ':' || v_today;
      v_id := public.notify_company(
        p_company_id,
        'low_stock',
        'warning',
        'مخزون منخفض: ' || r.name,
        'المتبقي ' || to_char(r.qty, 'FM999,999,990.####') ||
          ' — الحد الأدنى ' || to_char(r.min_stock, 'FM999,999,990.####'),
        'inventory',
        r.id,
        v_key
      );
    end if;

    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end loop;

  -- (b) Confirmed invoices still unpaid after 30 days.
  select count(*), coalesce(sum(s.total - s.paid_amount), 0)
    into v_count, v_amount
    from public.sales s
   where s.company_id = p_company_id
     and s.status = 'confirmed'
     and s.payment_status <> 'paid'
     and s.total > s.paid_amount
     and s.sale_date < now() - interval '30 days';

  if v_count > 0 then
    v_key := 'unpaid_sales:' || v_today;
    v_id := public.notify_company(
      p_company_id,
      'unpaid_sales',
      'warning',
      'فواتير آجلة متأخرة',
      v_count::text || ' فاتورة بإجمالي ' ||
        to_char(v_amount, 'FM999,999,990.00') ||
        ' ج.م متأخرة أكثر من 30 يوم.',
      'sales',
      null,
      v_key
    );
    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end if;

  -- (c) Subscription ending within a week (a lifetime licence never expires).
  select c.name, c.subscribed_until, coalesce(c.is_lifetime, false)
    into v_name, v_until, v_lifetime
    from public.companies c
   where c.id = p_company_id;

  if not v_lifetime
     and v_until is not null
     and v_until <= now() + interval '7 days' then
    v_key := 'subscription_expiring:' || to_char(v_until, 'YYYY-MM-DD');
    v_id := public.notify_company(
      p_company_id,
      'subscription_expiring',
      'critical',
      'الاشتراك ينتهي قريباً',
      'ينتهي اشتراك ' || coalesce(v_name, 'الشركة') || ' في ' ||
        to_char(v_until at time zone 'Africa/Cairo', 'YYYY-MM-DD') || '.',
      'subscription',
      null,
      v_key
    );
    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end if;

  return v_created;
end;
$$;

comment on function public.generate_company_alerts(uuid) is
  'Recomputes the standing alerts of a company (low stock, unpaid invoices, expiring subscription). Idempotent per day thanks to the dedupe keys. Returns how many new notifications were created.';

revoke all on function public.generate_company_alerts(uuid) from public;
revoke all on function public.generate_company_alerts(uuid) from anon;
grant execute on function public.generate_company_alerts(uuid) to authenticated;


-- ============================================================================
-- 6) Read side
-- ============================================================================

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
     and (p_only_unread is not true or r.notification_id is null)
   order by n.created_at desc
   limit least(greatest(coalesce(p_limit, 50), 1), 200);
$$;

comment on function public.my_notifications(uuid, integer, boolean) is
  'The newest notifications of the given company (or of every company the caller belongs to), with the caller''s own read state.';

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
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = auth.uid()
     );
$$;

comment on function public.my_unread_notification_count(uuid) is
  'How many notifications of the given company are still unread. Drives the app-bar badge.';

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
  on conflict (notification_id, user_id) do nothing;
end;
$$;

comment on function public.mark_notification_read(uuid) is
  'Marks one notification read for the calling user. A notification of a company the caller does not belong to is silently ignored.';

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
     where not exists (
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

comment on function public.mark_all_notifications_read() is
  'Marks every notification of the caller''s companies read for the caller. Returns how many rows became read.';

revoke all on function public.mark_all_notifications_read() from public;
revoke all on function public.mark_all_notifications_read() from anon;
grant execute on function public.mark_all_notifications_read() to authenticated;


-- ============================================================================
-- 7) Make the new tables and functions visible to PostgREST immediately
-- ============================================================================

-- PostgREST keeps its own schema cache. Until it reloads, the app can get
-- PGRST202 ("Could not find the function public.my_notifications") for objects
-- that already exist. This asks for the reload as part of the same run, so the
-- migration needs no separate step. NOTIFY with nothing listening is a no-op.
notify pgrst, 'reload schema';


-- ----------------------------------------------------------------------------
-- End of migration
-- ----------------------------------------------------------------------------
