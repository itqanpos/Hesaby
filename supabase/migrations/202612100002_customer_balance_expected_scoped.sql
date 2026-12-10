-- ============================================================================
-- Migration : 202612100002_customer_balance_expected_scoped.sql
-- Purpose   : Version the customer balance formula in the repository and scope
--             it to the customer's own company.
--
-- Why
--   public.customer_balance_expected(uuid) exists in the live database and
--   appears nowhere in this repository. A database rebuilt from migrations has
--   no such function at all, and the live one sums sales, returns, payments and
--   adjustments by customer_id only. A row recorded for that customer under
--   another company is therefore counted in the expected balance.
--
-- What changes
--   Nothing about the signature, the return type, the volatility, the security
--   mode or the search_path. Each of the four sums is additionally restricted
--   to the company the customer belongs to, read once from public.customers.
--   For a customer whose documents all sit in its own company - the normal
--   case - the returned value is unchanged. For a customer with a row under
--   another company, the returned value changes, and the change is the fix.
--
-- What this does not do
--   It writes no data and moves no stored balance. It does not reconcile
--   customers.balance against the ledger; that is a separate, owner-approved
--   decision.
--
-- Safe to run more than once.
-- ============================================================================

begin;

create or replace function public.customer_balance_expected(p_customer_id uuid)
returns numeric
language sql
stable
security definer
set search_path = 'public'
as $function$
  with v as (
    select c.company_id
      from public.customers c
     where c.id = p_customer_id
  )
  select coalesce((select sum(s.total - s.paid_amount)
                     from public.sales s
                    where s.customer_id = p_customer_id
                      and s.company_id = (select company_id from v)
                      and s.status = 'confirmed'), 0)
       - coalesce((select sum(r.total)
                     from public.sale_returns r
                    where r.customer_id = p_customer_id
                      and r.company_id = (select company_id from v)
                      and r.status = 'confirmed'
                      and r.refund_method = 'credit_note'), 0)
       - coalesce((select sum(cp.amount)
                     from public.customer_payments cp
                    where cp.customer_id = p_customer_id
                      and cp.company_id = (select company_id from v)), 0)
       + coalesce((select sum(a.amount)
                     from public.customer_balance_adjustments a
                    where a.customer_id = p_customer_id
                      and a.company_id = (select company_id from v)), 0);
$function$;

comment on function public.customer_balance_expected(uuid) is
  'Money the customer owes according to the documents, for one company:
   confirmed sale remainders, minus credit_note returns, minus payments,
   plus balance adjustments. Every term is restricted to the customer''s own
   company. Negative means the customer is in credit. Read-only.';

notify pgrst, 'reload schema';

commit;

-- ============================================================================
-- End of migration
-- ============================================================================
