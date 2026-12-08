-- ============================================================================
-- Repair   : 202612080002_customer_balance_repair.sql
-- Purpose  : Recompute customers.balance from the ledger for ONE company and
--            print every row it changed, before and after.
--
-- Run order:
--   1) 202612080002_customer_balance_truth.sql   (the trigger and constraint fix)
--   2) 202612080002_customer_balance_checks.sql  (before)
--   3) this file                                  (the repair)
--   4) 202612080002_customer_balance_checks.sql  (after: customers_wrong = 0)
--
-- Safe to run twice: the second run changes nothing, because a customer whose
-- balance already equals the ledger is skipped.
--
-- For another company, change the single id in the c_company line below.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Guard: refuse to run before the trigger fix, otherwise the balance would
-- drift again the moment the next sale is written straight in as confirmed.
-- ----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1
      from pg_trigger t
      join pg_class c on c.oid = t.tgrelid
     where c.relname = 'sales'
       and t.tgname  = 'trg_sales_apply_balance_insert'
  ) then
    raise exception
      'Run 202612080002_customer_balance_truth.sql first: the insert trigger is missing, so the balance would drift again straight away.';
  end if;
end $$;


-- ----------------------------------------------------------------------------
-- The repair. Prints only the customers it actually changed.
-- ----------------------------------------------------------------------------
begin;

with c_company as (
  select 'b81c68cb-a9e2-491f-85de-2c1ee9319758'::uuid as company_id
),
expected as (
  select c.id,
         c.name,
         c.balance,
         coalesce((select sum(s.total - s.paid_amount)
                     from public.sales s
                    where s.customer_id = c.id
                      and s.status = 'confirmed'), 0)
         - coalesce((select sum(p.amount)
                       from public.customer_payments p
                      where p.customer_id = c.id), 0) as expected
    from public.customers c
    join c_company on c_company.company_id = c.company_id
),
changed as (
  update public.customers c
     set balance = e.expected
    from expected e
   where c.id = e.id
     and c.balance is distinct from e.expected
  returning c.name                 as customer,
            e.balance              as balance_before,
            e.expected             as balance_after
)
select customer,
       balance_before,
       balance_after,
       balance_after - balance_before as change
  from changed
 order by abs(balance_after - balance_before) desc;

commit;

-- ============================================================================
-- End of repair
-- ============================================================================
