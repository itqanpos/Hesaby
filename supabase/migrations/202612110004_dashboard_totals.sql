-- ============================================================================
-- Migration : 202612110004_dashboard_totals.sql
-- Purpose   : One server-side aggregate for the dashboard and the invoices
--             screen, so the row cap of any single REST response cannot change
--             a number a company sees.
--
-- Why: the dashboard summed rows the app had loaded, and PostgREST caps a
-- response at 1000 rows by default. A company that grew past that cap saw
-- smaller totals with nothing to say they were truncated.
--
-- The app keeps its local sum as a fallback for when this function is missing.
--
-- Already applied on the project; this file is the repo's copy.
-- ============================================================================

begin;

create or replace function public.dashboard_totals(
  p_company_id uuid,
  p_branch_id uuid default null,
  p_from timestamptz default null,
  p_to timestamptz default null
)
returns jsonb
language sql
stable
security invoker
set search_path = public
as $fn$
with tz as (
  select coalesce(c.timezone, 'Africa/Cairo') as name
    from public.companies c
   where c.id = p_company_id
),
bounds as (
  select (date_trunc('day', now() at time zone tz.name) at time zone tz.name) as today_start,
         (date_trunc('month', now() at time zone tz.name) at time zone tz.name) as month_start,
         case when p_from is null or p_to is null then null
              else p_from - (p_to - p_from) end as prev_from,
         p_from as prev_to
    from tz
),
confirmed_sales as (
  select s.id, s.total, s.paid_amount, s.sale_date,
         greatest(s.total - s.paid_amount, 0) as due
    from public.sales s
   where s.company_id = p_company_id
     and s.status = 'confirmed'
     and (p_branch_id is null or s.branch_id = p_branch_id)
),
cur as (
  select * from confirmed_sales
   where (p_from is null or sale_date >= p_from)
     and (p_to is null or sale_date <= p_to)
),
prev as (
  select cs.* from confirmed_sales cs, bounds b
   where b.prev_from is not null
     and cs.sale_date >= b.prev_from
     and cs.sale_date < b.prev_to
),
tday as (
  select cs.* from confirmed_sales cs, bounds b
   where cs.sale_date >= b.today_start
),
mth as (
  select cs.* from confirmed_sales cs, bounds b
   where cs.sale_date >= b.month_start
),
pay as (
  select sp.payment_method as method, sum(sp.amount) as amount
    from public.sale_payments sp
    join cur on cur.id = sp.sale_id
   group by sp.payment_method
),
prod as (
  select si.product_id, sum(si.quantity) as quantity, sum(si.line_total) as revenue
    from public.sale_items si
    join cur on cur.id = si.sale_id
   group by si.product_id
),
top_products as (
  select p.product_id, pr.name, p.quantity, p.revenue
    from prod p
    left join public.products pr on pr.id = p.product_id
   order by p.revenue desc
   limit 5
),
days as (
  select gs::date as day_local
    from tz, generate_series(
           (date_trunc('day', now() at time zone tz.name) - interval '6 days'),
           date_trunc('day', now() at time zone tz.name),
           interval '1 day') gs
),
daily as (
  select d.day_local,
         coalesce(sum(cs.total), 0) as sales_total,
         count(cs.id) as invoices
    from days d
   cross join tz
    left join confirmed_sales cs
      on (cs.sale_date at time zone tz.name)::date = d.day_local
   group by d.day_local
)
select jsonb_build_object(
  'period', jsonb_build_object(
    'invoices',    (select count(*) from cur),
    'sales_total', coalesce((select sum(total) from cur), 0),
    'paid_total',  coalesce((select sum(paid_amount) from cur), 0),
    'due_total',   coalesce((select sum(due) from cur), 0)
  ),
  'previous', jsonb_build_object(
    'invoices',    (select count(*) from prev),
    'sales_total', coalesce((select sum(total) from prev), 0),
    'paid_total',  coalesce((select sum(paid_amount) from prev), 0),
    'due_total',   coalesce((select sum(due) from prev), 0)
  ),
  'today', jsonb_build_object(
    'invoices',    (select count(*) from tday),
    'sales_total', coalesce((select sum(total) from tday), 0),
    'paid_total',  coalesce((select sum(paid_amount) from tday), 0),
    'due_total',   coalesce((select sum(due) from tday), 0)
  ),
  'month', jsonb_build_object(
    'invoices',    (select count(*) from mth),
    'sales_total', coalesce((select sum(total) from mth), 0),
    'paid_total',  coalesce((select sum(paid_amount) from mth), 0),
    'due_total',   coalesce((select sum(due) from mth), 0)
  ),
  'payments', coalesce((
    select jsonb_agg(jsonb_build_object('method', method, 'amount', amount) order by amount desc)
      from pay), '[]'::jsonb),
  'top_products', coalesce((
    select jsonb_agg(jsonb_build_object(
             'product_id', product_id,
             'name', coalesce(name, 'صنف محذوف'),
             'quantity', quantity,
             'revenue', revenue) order by revenue desc)
      from top_products), '[]'::jsonb),
  'daily', coalesce((
    select jsonb_agg(jsonb_build_object(
             'day', day_local,
             'sales_total', sales_total,
             'invoices', invoices) order by day_local)
      from daily), '[]'::jsonb)
)
$fn$;

revoke all on function public.dashboard_totals(uuid, uuid, timestamptz, timestamptz) from public;
revoke all on function public.dashboard_totals(uuid, uuid, timestamptz, timestamptz) from anon;
grant execute on function public.dashboard_totals(uuid, uuid, timestamptz, timestamptz) to authenticated;

notify pgrst, 'reload schema';

commit;
