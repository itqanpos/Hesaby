-- ============================================================================
-- Migration : 20261217_customer_balance_expected_credit_amount.sql
-- Purpose   : Define the customer's expected balance the same way the database
--             itself defines it: subtract the part of a return that was
--             credited to the balance, not the whole return.
--
-- Why
--   apply_sale_return_status_change (the trigger on the draft -> confirmed
--   update, which is the path every confirmed return takes) reduces
--   customers.balance by v_credit:
--     credit_note  -> v_credit = total
--     cash / card  -> v_credit = total - cash_refund_amount
--     none         -> v_credit = 0
--   This function instead subtracted r.total for refund_method = 'credit_note'
--   only. A cash return larger than what was collected on its invoice is
--   credited to the customer by the trigger, but invisible here, so the
--   function reported money the customer no longer owes. On a customer with no
--   such return the two definitions agree; the tests on production showed a
--   zero gap, so this is a correctness fix for future rows, not a change to
--   today's numbers.
--
-- What changes
--   The return term becomes sum(r.credit_amount) over every confirmed return,
--   with no refund_method filter: 'none' returns carry credit_amount = 0, so
--   they drop out by themselves. Signature, return type, volatility, security
--   mode, search_path and company scoping are unchanged.
--
-- What this does not do
--   It writes no data, moves no stored balance and does not touch the trigger.
--   customers.balance is already written with credit_amount; this makes the
--   read agree with it.
--
-- Before running: this body is rebuilt from the repository's versioned copy
-- (202612100002_customer_balance_expected_scoped.sql). Confirm the live body
-- first with
--   select pg_get_functiondef('public.customer_balance_expected(uuid)'::regprocedure);
-- and if it differs, take the live body and change only the return term.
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
       - coalesce((select sum(r.credit_amount)
                     from public.sale_returns r
                    where r.customer_id = p_customer_id
                      and r.company_id = (select company_id from v)
                      and r.status = 'confirmed'), 0)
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
   confirmed sale remainders, minus the credited part of confirmed returns
   (credit_amount, which is the whole return for credit_note and the excess
   over the cash paid out for cash/card), minus payments, plus balance
   adjustments. Every term is restricted to the customer''s own company.
   Negative means the customer is in credit. Read-only.';

notify pgrst, 'reload schema';

commit;

-- ============================================================================
-- End of migration
-- ============================================================================
