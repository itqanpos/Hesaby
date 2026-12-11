-- ============================================================================
-- Migration : 202612110005_report_aggregate_rpcs.sql
-- Purpose   : Server-side aggregation for the reports screens.
--
-- Why: the reports data source read raw rows into the app and summed them
-- there. Several of those reads used `.limit(5000)`, so any company with more
-- than 5000 rows in a period got a silently truncated total (wrong profit,
-- wrong stock value, wrong receivables). These functions aggregate inside the
-- database, so the numbers are complete at any size and the app only renders.
--
-- Rules used by every function here:
--   * security definer, search_path = public
--   * the caller must be a member of p_company_id (is_company_member), so a
--     member of company A can never read company B
--   * execute is revoked from public and anon, granted to authenticated
--   * date filters keep the same columns the app used before, so a period
--     gives the same numbers it gave on small data:
--       - sales.sale_date        (timestamptz)
--       - sale_returns.return_date (date)
--       - stock_movements.created_at (timestamptz)
--       - expenses.expense_date   (date)
--       - purchases.purchase_date (date)
--       - supplier_payments.payment_date (date)
--       - customer_payments.created_at (timestamptz)
--   * a null p_from / p_to means "no bound on that side"
--
-- Safe to re-run (create or replace). No table or column change.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Profit & loss
-- ----------------------------------------------------------------------------
create or replace function public.report_profit_loss(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to   timestamptz default null
)
returns table (
  gross_revenue       numeric,
  return_total        numeric,
  net_revenue         numeric,
  cost_of_goods_sold  numeric,
  gross_profit        numeric,
  operating_expenses  numeric
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with s as (
    select coalesce(sum(x.total), 0) as v
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (p_from is null or x.sale_date >= p_from)
       and (p_to   is null or x.sale_date <= p_to)
  ),
  r as (
    select coalesce(sum(x.total), 0) as v
      from public.sale_returns x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (p_from is null or x.return_date >= p_from::date)
       and (p_to   is null or x.return_date <= p_to::date)
  ),
  m as (
    select coalesce(sum(
             case when x.movement_type = 'return_in'
                  then -(abs(x.quantity) * coalesce(x.unit_cost, 0))
                  else  (abs(x.quantity) * coalesce(x.unit_cost, 0))
             end), 0) as v
      from public.stock_movements x
     where x.company_id = p_company_id
       and x.movement_type in ('sale_out', 'return_in')
       and (p_from is null or x.created_at >= p_from)
       and (p_to   is null or x.created_at <= p_to)
  ),
  e as (
    select coalesce(sum(x.amount), 0) as v
      from public.expenses x
     where x.company_id = p_company_id
       and (p_from is null or x.expense_date >= p_from::date)
       and (p_to   is null or x.expense_date <= p_to::date)
  )
  select s.v,
         r.v,
         s.v - r.v,
         m.v,
         (s.v - r.v) - m.v,
         e.v
    from s, r, m, e;
end;
$$;


-- ----------------------------------------------------------------------------
-- 2) Profit per product
-- ----------------------------------------------------------------------------
create or replace function public.report_product_profit(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to   timestamptz default null
)
returns table (
  product_id     uuid,
  quantity_sold  numeric,
  revenue        numeric,
  cost           numeric,
  profit         numeric,
  invoice_count  integer
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with si as (
    select i.product_id,
           sum(i.quantity)             as qty,
           sum(i.line_total)           as rev,
           count(distinct i.sale_id)   as inv
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
       and (p_from is null or s.sale_date >= p_from)
       and (p_to   is null or s.sale_date <= p_to)
     group by i.product_id
  ),
  mv as (
    select x.product_id,
           sum(case when x.movement_type = 'return_in'
                    then -(abs(x.quantity) * coalesce(x.unit_cost, 0))
                    else  (abs(x.quantity) * coalesce(x.unit_cost, 0))
               end) as c
      from public.stock_movements x
     where x.company_id = p_company_id
       and x.movement_type in ('sale_out', 'return_in')
       and (p_from is null or x.created_at >= p_from)
       and (p_to   is null or x.created_at <= p_to)
     group by x.product_id
  )
  select coalesce(si.product_id, mv.product_id),
         coalesce(si.qty, 0),
         coalesce(si.rev, 0),
         coalesce(mv.c, 0),
         coalesce(si.rev, 0) - coalesce(mv.c, 0),
         coalesce(si.inv, 0)::integer
    from si
    full join mv on mv.product_id = si.product_id
   order by coalesce(si.rev, 0) - coalesce(mv.c, 0) desc;
end;
$$;


-- ----------------------------------------------------------------------------
-- 3) Top customers in a period
-- ----------------------------------------------------------------------------
create or replace function public.report_top_customers(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to   timestamptz default null,
  p_limit integer default 20
)
returns table (
  customer_id    uuid,
  invoice_count  integer,
  total_spent    numeric,
  total_paid     numeric,
  total_due      numeric
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with s as (
    select x.customer_id,
           count(*)          as cnt,
           sum(x.total)      as spent,
           sum(x.paid_amount) as paid
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and x.customer_id is not null
       and (p_from is null or x.sale_date >= p_from)
       and (p_to   is null or x.sale_date <= p_to)
     group by x.customer_id
  ),
  p as (
    select x.customer_id, sum(x.amount) as paid
      from public.customer_payments x
     where x.company_id = p_company_id
       and x.customer_id is not null
       and (p_from is null or x.created_at >= p_from)
       and (p_to   is null or x.created_at <= p_to)
     group by x.customer_id
  )
  select coalesce(s.customer_id, p.customer_id),
         coalesce(s.cnt, 0)::integer,
         coalesce(s.spent, 0),
         coalesce(s.paid, 0) + coalesce(p.paid, 0),
         coalesce(s.spent, 0) - (coalesce(s.paid, 0) + coalesce(p.paid, 0))
    from s
    full join p on p.customer_id = s.customer_id
   order by coalesce(s.spent, 0) desc
   limit greatest(coalesce(p_limit, 20), 1);
end;
$$;


-- ----------------------------------------------------------------------------
-- 4) Receivables (customers with a positive balance)
-- ----------------------------------------------------------------------------
create or replace function public.report_receivables(
  p_company_id uuid
)
returns table (
  customer_id    uuid,
  customer_name  text,
  phone          text,
  balance        numeric
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  select c.id,
         c.name,
         nullif(btrim(coalesce(c.phone, '')), ''),
         c.balance
    from public.customers c
   where c.company_id = p_company_id
     and c.balance > 0
   order by c.balance desc;
end;
$$;


-- ----------------------------------------------------------------------------
-- 5) Payables per supplier in a period
-- ----------------------------------------------------------------------------
create or replace function public.report_payables(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to   timestamptz default null
)
returns table (
  supplier_id      uuid,
  invoice_count    integer,
  total_purchases  numeric,
  total_paid       numeric,
  total_due        numeric
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with pu as (
    select x.supplier_id,
           count(*)     as cnt,
           sum(x.total) as purchases
      from public.purchases x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and x.supplier_id is not null
       and (p_from is null or x.purchase_date >= p_from::date)
       and (p_to   is null or x.purchase_date <= p_to::date)
     group by x.supplier_id
  ),
  pa as (
    select x.supplier_id, sum(x.amount) as paid
      from public.supplier_payments x
     where x.company_id = p_company_id
       and x.supplier_id is not null
       and (p_from is null or x.payment_date >= p_from::date)
       and (p_to   is null or x.payment_date <= p_to::date)
     group by x.supplier_id
  )
  select coalesce(pu.supplier_id, pa.supplier_id),
         coalesce(pu.cnt, 0)::integer,
         coalesce(pu.purchases, 0),
         coalesce(pa.paid, 0),
         coalesce(pu.purchases, 0) - coalesce(pa.paid, 0)
    from pu
    full join pa on pa.supplier_id = pu.supplier_id
   order by coalesce(pu.purchases, 0) - coalesce(pa.paid, 0) desc;
end;
$$;


-- ----------------------------------------------------------------------------
-- 6) Stock valuation
-- ----------------------------------------------------------------------------
create or replace function public.report_stock_valuation(
  p_company_id uuid,
  p_branch_id  uuid default null
)
returns table (
  product_id        uuid,
  quantity_on_hand  numeric,
  average_cost      numeric,
  total_value       numeric
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id,
           sum(x.quantity_on_hand)                             as qty,
           sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) as val
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  )
  select b.product_id,
         b.qty,
         case when b.qty > 0 then b.val / b.qty else 0 end,
         b.val
    from b
   order by b.val desc;
end;
$$;


-- ----------------------------------------------------------------------------
-- 7) Low stock
-- ----------------------------------------------------------------------------
create or replace function public.report_low_stock(
  p_company_id uuid,
  p_branch_id  uuid default null
)
returns table (
  product_id        uuid,
  product_name      text,
  quantity_on_hand  numeric,
  min_stock         numeric,
  deficit           numeric
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id, sum(x.quantity_on_hand) as qty
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  )
  select p.id,
         p.name,
         coalesce(b.qty, 0),
         p.min_stock,
         p.min_stock - coalesce(b.qty, 0)
    from public.products p
    left join b on b.product_id = p.id
   where p.company_id = p_company_id
     and p.min_stock is not null
     and p.min_stock > 0
     and coalesce(b.qty, 0) <= p.min_stock
   order by p.min_stock - coalesce(b.qty, 0) desc;
end;
$$;


-- ----------------------------------------------------------------------------
-- 8) Dead stock
-- ----------------------------------------------------------------------------
create or replace function public.report_dead_stock(
  p_company_id uuid,
  p_branch_id  uuid default null,
  p_cutoff     timestamptz default null
)
returns table (
  product_id        uuid,
  quantity_on_hand  numeric,
  stock_value       numeric,
  last_sold_at      timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id,
           sum(x.quantity_on_hand)                              as qty,
           sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) as val
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  last_sold as (
    select i.product_id, max(s.sale_date) as sold_at
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
     group by i.product_id
  )
  select b.product_id,
         b.qty,
         b.val,
         ls.sold_at
    from b
    left join last_sold ls on ls.product_id = b.product_id
   where p_cutoff is null
      or ls.sold_at is null
      or ls.sold_at < p_cutoff
   order by b.val desc;
end;
$$;


-- ----------------------------------------------------------------------------
-- 9) Expenses in a period (monthly buckets)
-- ----------------------------------------------------------------------------
create or replace function public.report_expenses_summary(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to   timestamptz default null
)
returns table (
  expense_month  date,
  total_amount   numeric,
  expense_count  integer
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  select date_trunc('month', x.expense_date)::date,
         sum(x.amount),
         count(*)::integer
    from public.expenses x
   where x.company_id = p_company_id
     and (p_from is null or x.expense_date >= p_from::date)
     and (p_to   is null or x.expense_date <= p_to::date)
   group by 1
   order by 1;
end;
$$;


-- ----------------------------------------------------------------------------
-- Permissions: no anon, no public. Members only, through the functions above.
-- ----------------------------------------------------------------------------
revoke all on function public.report_profit_loss(uuid, timestamptz, timestamptz) from public, anon;
revoke all on function public.report_product_profit(uuid, timestamptz, timestamptz) from public, anon;
revoke all on function public.report_top_customers(uuid, timestamptz, timestamptz, integer) from public, anon;
revoke all on function public.report_receivables(uuid) from public, anon;
revoke all on function public.report_payables(uuid, timestamptz, timestamptz) from public, anon;
revoke all on function public.report_stock_valuation(uuid, uuid) from public, anon;
revoke all on function public.report_low_stock(uuid, uuid) from public, anon;
revoke all on function public.report_dead_stock(uuid, uuid, timestamptz) from public, anon;
revoke all on function public.report_expenses_summary(uuid, timestamptz, timestamptz) from public, anon;

grant execute on function public.report_profit_loss(uuid, timestamptz, timestamptz) to authenticated;
grant execute on function public.report_product_profit(uuid, timestamptz, timestamptz) to authenticated;
grant execute on function public.report_top_customers(uuid, timestamptz, timestamptz, integer) to authenticated;
grant execute on function public.report_receivables(uuid) to authenticated;
grant execute on function public.report_payables(uuid, timestamptz, timestamptz) to authenticated;
grant execute on function public.report_stock_valuation(uuid, uuid) to authenticated;
grant execute on function public.report_low_stock(uuid, uuid) to authenticated;
grant execute on function public.report_dead_stock(uuid, uuid, timestamptz) to authenticated;
grant execute on function public.report_expenses_summary(uuid, timestamptz, timestamptz) to authenticated;

notify pgrst, 'reload schema';
