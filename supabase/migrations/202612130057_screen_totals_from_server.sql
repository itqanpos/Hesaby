-- ============================================================================
-- Migration : 202612130057_screen_totals_from_server.sql
-- Purpose   : The numbers on four screens come from the database, not from the
--             rows the device happened to load.
--
-- NOT EXECUTED. Written for review; nothing here has run on any database.
--
-- Why
--   Four screens add up a list that the device fetched:
--
--   * المصروفات  — `expenses_page.dart:148` sums the loaded list and ignores
--                  the search box the list is filtered by, so the total and the
--                  rows below it describe two different sets.
--   * تقرير الخزنة — `cash_report_providers.dart:61` loads at most 20,000
--                  movements (newest first) and computes the opening balance
--                  and the in/out totals from that page. Past 20,000 the oldest
--                  movements are missing, which is exactly what the opening
--                  balance needs.
--   * السلف      — `advances_page.dart:124` sums the loaded list, and the
--                  repository asks for at most 200 advances.
--   * الرواتب    — `salaries_page.dart:232` sums the loaded list, and the
--                  repository asks for at most 500 salaries.
--
--   This is the same class of bug as the «غير محصل» card (4,219.25 on the
--   screen against 330 from the server): a page of rows standing in for a total.
--
-- What this adds
--   Four read-only functions, one per screen. Each returns exactly the figures
--   that screen shows, computed in one statement over the whole table.
--   Every function:
--     * checks `is_company_member(p_company_id)` and raises 42501 otherwise;
--     * is `stable security definer` with `set search_path = public`;
--     * is revoked from public and anon, granted to authenticated.
--
-- What this does not do
--   * It writes nothing and changes no table.
--   * It does not change any existing function or screen.
--   * It does not decide labels: the cash breakdown returns raw
--     category/source values and the app keeps its own Arabic labels.
--
-- Safe to run more than once.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) المصروفات
-- ---------------------------------------------------------------------------
-- Mirrors the screen: date range, optional branch, and the search box that
-- matches description, category name or reference (the three fields
-- `expenses_page.dart:_filter` looks at).
create or replace function public.expenses_totals(
  p_company_id uuid,
  p_branch_id uuid default null,
  p_from date default null,
  p_to date default null,
  p_search text default null
)
returns table (
  expenses_count bigint,
  expenses_total numeric
)
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_search text := nullif(btrim(coalesce(p_search, '')), '');
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      count(*)::bigint,
      coalesce(sum(e.amount), 0)::numeric
    from public.expenses e
    left join public.cash_categories c on c.id = e.category_id
    where e.company_id = p_company_id
      and (p_branch_id is null or e.branch_id = p_branch_id)
      and (p_from is null or e.expense_date >= p_from)
      and (p_to is null or e.expense_date <= p_to)
      and (
        v_search is null
        or position(v_search in lower(e.description)) > 0
        or position(v_search in lower(coalesce(c.name, ''))) > 0
        or position(v_search in lower(coalesce(e.reference, ''))) > 0
      );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 2) تقرير الخزنة
-- ---------------------------------------------------------------------------
-- Opening balance is every movement before the period; the period totals are
-- the movements inside it. Counts come back too, so the screen can say how many
-- movements a figure covers.
create or replace function public.cash_report_totals(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to timestamptz default null
)
returns table (
  opening_balance numeric,
  total_in numeric,
  total_out numeric,
  closing_balance numeric,
  movements_count bigint,
  cash_in numeric,
  cash_out numeric,
  card_in numeric,
  card_out numeric
)
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_opening numeric := 0;
  v_in numeric := 0;
  v_out numeric := 0;
  v_count bigint := 0;
  v_cash_in numeric := 0;
  v_cash_out numeric := 0;
  v_card_in numeric := 0;
  v_card_out numeric := 0;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_from is not null then
    select coalesce(sum(
             case when t.direction = 'in' then t.amount else -t.amount end
           ), 0)
      into v_opening
      from public.cash_transactions t
     where t.company_id = p_company_id
       and t.transaction_date < p_from;
  end if;

  select
    coalesce(sum(case when t.direction = 'in' then t.amount else 0 end), 0),
    coalesce(sum(case when t.direction = 'out' then t.amount else 0 end), 0),
    count(*),
    coalesce(sum(case when t.direction = 'in'
                       and ca.type = 'cash' then t.amount else 0 end), 0),
    coalesce(sum(case when t.direction = 'out'
                       and ca.type = 'cash' then t.amount else 0 end), 0),
    coalesce(sum(case when t.direction = 'in'
                       and ca.type = 'card' then t.amount else 0 end), 0),
    coalesce(sum(case when t.direction = 'out'
                       and ca.type = 'card' then t.amount else 0 end), 0)
    into v_in, v_out, v_count, v_cash_in, v_cash_out, v_card_in, v_card_out
    from public.cash_transactions t
    left join public.cash_accounts ca on ca.id = t.account_id
   where t.company_id = p_company_id
     and (p_from is null or t.transaction_date >= p_from)
     and (p_to is null or t.transaction_date <= p_to);

  return query select
    v_opening,
    v_in,
    v_out,
    v_opening + v_in - v_out,
    v_count,
    v_cash_in,
    v_cash_out,
    v_card_in,
    v_card_out;
end;
$function$;

-- The breakdown rows behind the cash report. Raw values only: the app keeps its
-- Arabic labels, the database keeps the money.
create or replace function public.cash_report_breakdown(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to timestamptz default null
)
returns table (
  bucket_kind text,      -- 'account' or 'category'
  bucket_id uuid,
  bucket_name text,      -- account name, category name, or null
  source_type text,
  direction text,
  total numeric,
  movements_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select 'account'::text, t.account_id, ca.name, null::text,
           t.direction, sum(t.amount), count(*)
      from public.cash_transactions t
      left join public.cash_accounts ca on ca.id = t.account_id
     where t.company_id = p_company_id
       and (p_from is null or t.transaction_date >= p_from)
       and (p_to is null or t.transaction_date <= p_to)
     group by t.account_id, ca.name, t.direction
  union all
    select 'category'::text, t.category_id, cc.name, t.source_type,
           t.direction, sum(t.amount), count(*)
      from public.cash_transactions t
      left join public.cash_categories cc on cc.id = t.category_id
     where t.company_id = p_company_id
       and (p_from is null or t.transaction_date >= p_from)
       and (p_to is null or t.transaction_date <= p_to)
     group by t.category_id, cc.name, t.source_type, t.direction;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 3) السلف
-- ---------------------------------------------------------------------------
-- "Open" is the same rule the screen uses: an advance with money still to be
-- deducted.
create or replace function public.employee_advances_totals(
  p_company_id uuid
)
returns table (
  advances_count bigint,
  open_count bigint,
  open_remaining numeric,
  total_paid numeric
)
language plpgsql
stable
security definer
set search_path = public
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      count(*)::bigint,
      count(*) filter (where a.remaining_amount > 0)::bigint,
      coalesce(sum(a.remaining_amount) filter (where a.remaining_amount > 0), 0),
      coalesce(sum(a.amount), 0)
    from public.employee_advances a
    where a.company_id = p_company_id;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 4) الرواتب
-- ---------------------------------------------------------------------------
-- One month, the same month the screen is showing.
create or replace function public.payroll_totals(
  p_company_id uuid,
  p_month date
)
returns table (
  salaries_count bigint,
  net_total numeric,
  paid_total numeric,
  unpaid_total numeric
)
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_month date := date_trunc('month', p_month)::date;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      count(*)::bigint,
      coalesce(sum(s.net_amount), 0),
      coalesce(sum(s.net_amount) filter (where s.paid_at is not null), 0),
      coalesce(sum(s.net_amount) filter (where s.paid_at is null), 0)
    from public.employee_salaries s
    where s.company_id = p_company_id
      and s.salary_month = v_month;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 5) Access
-- ---------------------------------------------------------------------------

revoke all on function public.expenses_totals(uuid, uuid, date, date, text)
  from public, anon;
revoke all on function public.cash_report_totals(uuid, timestamptz, timestamptz)
  from public, anon;
revoke all on function public.cash_report_breakdown(uuid, timestamptz, timestamptz)
  from public, anon;
revoke all on function public.employee_advances_totals(uuid)
  from public, anon;
revoke all on function public.payroll_totals(uuid, date)
  from public, anon;

grant execute on function public.expenses_totals(uuid, uuid, date, date, text)
  to authenticated;
grant execute on function public.cash_report_totals(uuid, timestamptz, timestamptz)
  to authenticated;
grant execute on function public.cash_report_breakdown(uuid, timestamptz, timestamptz)
  to authenticated;
grant execute on function public.employee_advances_totals(uuid)
  to authenticated;
grant execute on function public.payroll_totals(uuid, date)
  to authenticated;

-- ---------------------------------------------------------------------------
-- 6) Checks
-- ---------------------------------------------------------------------------

do $$
declare
  v_missing text := '';
  v_fn text;
begin
  foreach v_fn in array array[
    'expenses_totals(uuid,uuid,date,date,text)',
    'cash_report_totals(uuid,timestamp with time zone,timestamp with time zone)',
    'cash_report_breakdown(uuid,timestamp with time zone,timestamp with time zone)',
    'employee_advances_totals(uuid)',
    'payroll_totals(uuid,date)'
  ] loop
    if to_regprocedure('public.' || v_fn) is null then
      v_missing := v_missing || v_fn || ' ';
    end if;
  end loop;

  if v_missing <> '' then
    raise exception 'missing functions: %', v_missing;
  end if;

  raise notice 'screen totals functions are in place';
end $$;

commit;
