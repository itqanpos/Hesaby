-- ============================================================================
-- Migration : 202612080005_notify_stock_requests.sql
-- Purpose   : Turn a rep's supply request into a row in the company inbox.
--
--   202612080001 built the inbox — public.notifications, per-user read state,
--   notify_company() as the only writer, and a trigger that raises low-stock
--   alerts. Nothing ever wrote a row for a supply request (طلب توريد بضاعة),
--   which is why the team screen shows an orange banner while the notifications
--   screen stays empty: the banner counts pending rows of custody_stock_requests, and
--   the inbox has never heard of them.
--
--   This migration adds one AFTER INSERT trigger on public.custody_stock_requests that
--   calls notify_company(). One notification per request, addressed to the
--   whole company, with a dedupe key tied to the request id so a re-run or a
--   duplicate delivery cannot produce two rows.
--
--   The banner is left alone: it counts requests that are still pending, which
--   is a different question from "have you read the alert". Reading the
--   notification does not change the request's status, and approving or
--   rejecting the request does not delete the notification.
--
-- Security  : the trigger function is SECURITY DEFINER and only calls
--             notify_company(), so it writes with the definer's rights and
--             clients still cannot forge an alert. RLS on notifications is
--             untouched: members keep reading their own company's rows.
-- Repeatable: the function is created or replaced, the trigger is dropped and
--             recreated, and the whole trigger step is skipped with a notice if
--             public.custody_stock_requests does not exist in this database.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) The writer
-- ----------------------------------------------------------------------------

create or replace function public.notify_stock_request_created()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_row     jsonb := to_jsonb(new);
  v_company uuid;
  v_status  text;
  v_items   jsonb;
  v_count   integer;
  v_body    text;
begin
  v_company := nullif(v_row->>'company_id', '')::uuid;
  if v_company is null then
    return new;
  end if;

  -- Only a fresh, still-pending request is news. A row inserted straight into
  -- another status (a backfill, an import) is not something to wake an admin for.
  v_status := coalesce(nullif(v_row->>'status', ''), 'pending');
  if v_status <> 'pending' then
    return new;
  end if;

  v_items := v_row->'items';
  v_count := case
               when v_items is null then 0
               when jsonb_typeof(v_items) = 'array' then jsonb_array_length(v_items)
               else 0
             end;

  v_body := case
              when v_count > 0 then 'طلب المندوب توريد ' || v_count || ' صنف — بانتظار الموافقة.'
              else 'طلب مندوب جديد بانتظار الموافقة.'
            end;

  perform public.notify_company(
    p_company_id => v_company,
    p_type       => 'stock_request',
    p_severity   => 'warning',
    p_title      => 'طلب توريد بضاعة جديد',
    p_body       => v_body,
    p_route      => 'custody-requests',
    p_entity_id  => nullif(v_row->>'id', '')::uuid,
    p_dedupe_key => 'stock_request:' || coalesce(v_row->>'id', '')
  );

  return new;
end;
$$;

comment on function public.notify_stock_request_created() is
  'AFTER INSERT trigger on custody_stock_requests: writes one company notification per new pending supply request.';

-- ----------------------------------------------------------------------------
-- 2) The trigger
-- ----------------------------------------------------------------------------
-- public.custody_stock_requests is the table the team screen reads through
-- admin_list_stock_requests(): confirmed on the live project by probing
-- PostgREST (the table answers 200; public.stock_requests answers PGRST205).
-- Its columns that this migration relies on are id, company_id, status and
-- items. The table is not created by a migration in this repository, so the
-- trigger step is still guarded: a database without it gets a notice instead of
-- a failed migration, and everything above still installs.

do $$
begin
  if to_regclass('public.custody_stock_requests') is null then
    raise notice 'public.custody_stock_requests is missing; the supply-request trigger was not installed';
    return;
  end if;

  execute 'drop trigger if exists trg_notify_stock_request_created on public.custody_stock_requests';
  execute 'create trigger trg_notify_stock_request_created
             after insert on public.custody_stock_requests
             for each row execute function public.notify_stock_request_created()';
end;
$$;

-- ----------------------------------------------------------------------------
-- 3) PostgREST cache
-- ----------------------------------------------------------------------------

notify pgrst, 'reload schema';
