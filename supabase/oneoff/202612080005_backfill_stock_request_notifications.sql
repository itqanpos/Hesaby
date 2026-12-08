-- ============================================================================
-- One-off  : 202612080005_backfill_stock_request_notifications.sql
-- Purpose  : Write the inbox notifications that the new trigger could not have
--            written for requests that already existed.
--
--   Migration 202612080005 adds an AFTER INSERT trigger on public.custody_stock_requests,
--   so it only fires for requests created after it runs. The pending requests a
--   company already has keep showing as the orange banner and stay invisible in
--   the notifications screen. This script writes those missing rows.
--
--   It writes exactly what the trigger writes — same type, severity, title, body,
--   route, entity_id and dedupe_key (`stock_request:<request id>`) — so a request
--   that already has its row is skipped by notify_company()'s dedupe index, and
--   running this twice inserts nothing the second time.
--
--   Scope    : one company only, b81c68cb-a9e2-491f-85de-2c1ee9319758.
--   Touches  : only public.notifications, only through public.notify_company().
--              No request is modified, no read state is created (the rows are
--              unread for every member, which is the point).
--
--   Run it after 202612080005. Paste the three statements in order and read the
--   BEFORE grid, the notice, then the AFTER grid.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) BEFORE — what the company has now
-- ----------------------------------------------------------------------------
select
  'before' as phase,
  (select count(*)
     from public.custody_stock_requests
    where company_id = 'b81c68cb-a9e2-491f-85de-2c1ee9319758'
      and status = 'pending')                              as pending_requests,
  (select count(*)
     from public.notifications
    where company_id = 'b81c68cb-a9e2-491f-85de-2c1ee9319758'
      and type = 'stock_request')                          as stock_request_notifications;

-- The pending requests one by one, with the notification each one should have.
select
  r.id                                    as request_id,
  r.created_at,
  jsonb_array_length(coalesce(r.items, '[]'::jsonb)) as items,
  n.id is not null                        as has_notification
from public.custody_stock_requests r
left join public.notifications n
       on n.company_id = r.company_id
      and n.dedupe_key = 'stock_request:' || r.id
where r.company_id = 'b81c68cb-a9e2-491f-85de-2c1ee9319758'
  and r.status = 'pending'
order by r.created_at;


-- ----------------------------------------------------------------------------
-- 2) The backfill
-- ----------------------------------------------------------------------------
do $$
declare
  v_company  uuid := 'b81c68cb-a9e2-491f-85de-2c1ee9319758';
  r          record;
  v_items    jsonb;
  v_count    integer;
  v_body     text;
  v_inserted integer := 0;
  v_skipped  integer := 0;
  v_new_id   uuid;
begin
  if to_regclass('public.custody_stock_requests') is null then
    raise exception 'public.custody_stock_requests does not exist in this database';
  end if;

  for r in
    select id, items
      from public.custody_stock_requests
     where company_id = v_company
       and status = 'pending'
     order by created_at
  loop
    v_items := r.items;
    v_count := case
                 when v_items is null then 0
                 when jsonb_typeof(v_items) = 'array' then jsonb_array_length(v_items)
                 else 0
               end;

    v_body := case
                when v_count > 0 then 'طلب المندوب توريد ' || v_count || ' صنف — بانتظار الموافقة.'
                else 'طلب مندوب جديد بانتظار الموافقة.'
              end;

    v_new_id := public.notify_company(
      p_company_id => v_company,
      p_type       => 'stock_request',
      p_severity   => 'warning',
      p_title      => 'طلب توريد بضاعة جديد',
      p_body       => v_body,
      p_route      => 'custody-requests',
      p_entity_id  => r.id,
      p_dedupe_key => 'stock_request:' || r.id
    );

    if v_new_id is null then
      v_skipped := v_skipped + 1;   -- the dedupe key was already used
    else
      v_inserted := v_inserted + 1;
    end if;
  end loop;

  raise notice 'stock_request backfill: % inserted, % already had a notification', v_inserted, v_skipped;
end $$;


-- ----------------------------------------------------------------------------
-- 3) AFTER — the same two questions again
-- ----------------------------------------------------------------------------
select
  'after' as phase,
  (select count(*)
     from public.custody_stock_requests
    where company_id = 'b81c68cb-a9e2-491f-85de-2c1ee9319758'
      and status = 'pending')                              as pending_requests,
  (select count(*)
     from public.notifications
    where company_id = 'b81c68cb-a9e2-491f-85de-2c1ee9319758'
      and type = 'stock_request')                          as stock_request_notifications;

-- Any pending request still without a notification? This grid should be empty.
select
  r.id                                    as request_id,
  r.created_at
from public.custody_stock_requests r
left join public.notifications n
       on n.company_id = r.company_id
      and n.dedupe_key = 'stock_request:' || r.id
where r.company_id = 'b81c68cb-a9e2-491f-85de-2c1ee9319758'
  and r.status = 'pending'
  and n.id is null;
