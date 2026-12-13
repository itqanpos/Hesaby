-- ============================================================================
-- verify_screen_totals.sql — read-only checks for migration 057
--
-- Not a migration. Run it after 057 is applied, on one company at a time.
-- Replace the uuid below with the company being checked. Nothing here writes.
--
-- The rule: a number is only trusted when two different formulations agree.
-- Each block below computes the same figure a second way — grouping first and
-- summing the groups, or counting rows separately from summing amounts — so a
-- mistake inside the new function cannot hide behind itself.
-- ============================================================================

with target as (
  select '00000000-0000-0000-0000-000000000000'::uuid as company_id
),

-- ---------------------------------------------------------------------------
-- 1) المصروفات: the function's total against a grouped recomputation
-- ---------------------------------------------------------------------------
fn_expenses as (
  select * from public.expenses_totals((select company_id from target))
),
grouped_expenses as (
  select
    coalesce(sum(per_month.total), 0) as total,
    coalesce(sum(per_month.rows), 0) as rows
  from (
    select date_trunc('month', e.expense_date) as m,
           sum(e.amount) as total,
           count(*) as rows
      from public.expenses e
     where e.company_id = (select company_id from target)
     group by 1
  ) per_month
),

-- ---------------------------------------------------------------------------
-- 2) الخزنة: totals, plus the identity opening + in − out = closing
-- ---------------------------------------------------------------------------
fn_cash as (
  select * from public.cash_report_totals((select company_id from target))
),
independent_cash as (
  select
    (select coalesce(sum(case when direction = 'in' then amount else -amount end), 0)
       from public.cash_transactions
      where company_id = (select company_id from target)) as net_all,
    (select count(*) from public.cash_transactions
      where company_id = (select company_id from target)) as rows_all
),

-- ---------------------------------------------------------------------------
-- 3) السلف: total against a per-employee regrouping
-- ---------------------------------------------------------------------------
fn_advances as (
  select * from public.employee_advances_totals((select company_id from target))
),
grouped_advances as (
  select
    coalesce(sum(per_employee.total), 0) as total,
    coalesce(sum(per_employee.rows), 0) as rows
  from (
    select a.employee_id, sum(a.amount) as total, count(*) as rows
      from public.employee_advances a
     where a.company_id = (select company_id from target)
     group by 1
  ) per_employee
),

-- ---------------------------------------------------------------------------
-- 4) الرواتب: net total against a per-employee regrouping for the same month
-- ---------------------------------------------------------------------------
fn_payroll as (
  select * from public.payroll_totals(
    (select company_id from target),
    date_trunc('month', now())::date
  )
),
grouped_payroll as (
  select
    coalesce(sum(per_employee.net), 0) as net,
    coalesce(sum(per_employee.rows), 0) as rows
  from (
    select s.employee_id, sum(s.net_amount) as net, count(*) as rows
      from public.employee_salaries s
     where s.company_id = (select company_id from target)
       and s.salary_month = date_trunc('month', now())::date
     group by 1
  ) per_employee
)

select 'expenses' as check_name,
       f.expenses_count as fn_count,
       g.rows as recomputed_count,
       f.expenses_total as fn_total,
       g.total as recomputed_total,
       (f.expenses_count = g.rows and f.expenses_total = g.total) as matches
  from fn_expenses f, grouped_expenses g
union all
select 'cash',
       c.movements_count,
       i.rows_all,
       c.closing_balance,
       i.net_all,
       (c.movements_count = i.rows_all and c.closing_balance = i.net_all)
  from fn_cash c, independent_cash i
union all
select 'advances',
       a.advances_count,
       g.rows,
       a.total_paid,
       g.total,
       (a.advances_count = g.rows and a.total_paid = g.total)
  from fn_advances a, grouped_advances g
union all
select 'payroll (this month)',
       p.salaries_count,
       g.rows,
       p.net_total,
       g.net,
       (p.salaries_count = g.rows and p.net_total = g.net)
  from fn_payroll p, grouped_payroll g;

-- The cash identity, on its own line because it must hold for every period:
--   opening + total_in − total_out = closing_balance
-- Run it for a period as well, not just for "all time":
--
--   select * from public.cash_report_totals(
--     '<company uuid>',
--     now() - interval '30 days',
--     now()
--   );
