-- ============================================================================
-- Migration : 202612120011_payroll_in_profit_loss.sql
-- Purpose   : Payroll is part of the profit and loss statement.
--
-- report_profit_loss() summed public.expenses only. Salaries live in
-- public.employee_salaries, which nothing in the report read, so a shop paying
-- 10,000 a month reported a profit overstated by 120,000 a year.
--
-- The rule (accountant, 2026-12-12):
--   * the expense belongs to the month the salary is for (salary_month), not
--     the day it was paid: unpaid salaries are an expense and a liability in
--     the same month;
--   * the expense is the gross entitlement: base + bonuses - deductions;
--   * advances deducted from a payslip are NOT taken off the expense. An
--     advance is an asset the moment it is handed over, and the deduction
--     consumes that asset; it is never a profit-and-loss item;
--   * what was paid in cash is the net amount (entitlement minus the advances
--     deducted). The difference between the entitlement and the cash paid is
--     salaries payable, and it is not a cost of the period's cash.
--
-- The function gains one column, salaries_expense, so the screen can show the
-- payroll line on its own instead of folding it into "المصروفات التشغيلية".
-- operating_expenses keeps its old meaning (the expenses table only), so the
-- two lines add up rather than double counting.
--
-- Postgres cannot change a function's return type with create or replace, so
-- the function is dropped and recreated. Its grants are restored below.
--
-- Provenance: the body below is the live definition (dumped 2026-12-12) with
-- the payroll CTE and the extra output column added. Nothing else changed.
-- Safe to re-run.
-- ============================================================================

drop function if exists public.report_profit_loss(uuid, timestamptz, timestamptz);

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
  operating_expenses  numeric,
  salaries_expense    numeric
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
  ),
  sal as (
    -- Accrual: the month the salary is for. The gross entitlement, so the
    -- advances deducted from a payslip stay out of the profit statement.
    select coalesce(sum(
             coalesce(x.base_amount, 0)
             + coalesce(x.bonuses, 0)
             - coalesce(x.deductions, 0)
           ), 0) as v
      from public.employee_salaries x
     where x.company_id = p_company_id
       and (p_from is null or x.salary_month >= p_from::date)
       and (p_to   is null or x.salary_month <= p_to::date)
  )
  select s.v,
         r.v,
         s.v - r.v,
         m.v,
         (s.v - r.v) - m.v,
         e.v,
         sal.v
    from s, r, m, e, sal;
end;
$$;

comment on function public.report_profit_loss(uuid, timestamptz, timestamptz) is
  'Revenue net of returns, cost of goods sold, operating expenses from the
   expenses table, and payroll accrued by salary month (base + bonuses -
   deductions). Salaries are a separate column so the two expense lines add up
   without double counting.';

revoke all on function public.report_profit_loss(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.report_profit_loss(uuid, timestamptz, timestamptz) to authenticated;


-- ----------------------------------------------------------------------------
-- Post-run check (by hand, not part of the migration)
--
--   select pg_get_functiondef('public.report_profit_loss'::regproc);
--   select * from public.report_profit_loss('<company uuid>'::uuid, null, null);
--
-- Expected: the body has a "sal as" CTE over employee_salaries filtered on
-- salary_month, and the result carries a seventh column, salaries_expense.
-- A company with no payroll rows shows 0 there.
-- ============================================================================
