-- ============================================================================
-- Check queries : 202612080002_customer_balance_truth.sql
-- Purpose       : Read-only. Show the stored customer balance next to what the
--                 ledger says it should be, for every company. Run this before
--                 the repair migration and again after it; the second run is
--                 the proof.
--
-- What "should be" means: the sum of every confirmed sale's unpaid remainder
-- (total - paid_amount) minus every payment received. A negative result is a
-- credit; it is kept, not floored, which is what the migration changes.
--
-- Nothing here writes anything.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Every company at a glance: how many customers are wrong and by how much.
-- ----------------------------------------------------------------------------
with expected as (
  select c.id,
         c.company_id,
         c.balance,
         coalesce((select sum(s.total - s.paid_amount)
                     from public.sales s
                    where s.customer_id = c.id
                      and s.status = 'confirmed'), 0)
         - coalesce((select sum(p.amount)
                       from public.customer_payments p
                      where p.customer_id = c.id), 0) as expected
    from public.customers c
)
select co.name                                                as company,
       count(*)                                               as customers,
       count(*) filter (where e.balance is distinct from e.expected) as customers_wrong,
       sum(e.balance)                                         as stored_total,
       sum(e.expected)                                        as expected_total,
       sum(e.balance - e.expected)                            as difference
  from expected e
  join public.companies co on co.id = e.company_id
 group by co.name
 order by abs(sum(e.balance - e.expected)) desc;


-- ----------------------------------------------------------------------------
-- 2) The wrong customers in one company, worst first. This is the list the
--    repair migration will touch.
-- ----------------------------------------------------------------------------
with expected as (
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
   where c.company_id = 'b81c68cb-a9e2-491f-85de-2c1ee9319758'
)
select name                                    as customer,
       balance                                 as stored_now,
       expected                                as should_be,
       expected - balance                      as correction
  from expected
 where balance is distinct from expected
 order by abs(expected - balance) desc
 limit 50;


-- ----------------------------------------------------------------------------
-- 3) Why it drifted, per company: sales that arrived already confirmed (never
--    went through draft, so the UPDATE-only trigger never saw them) and
--    payments that were larger than the balance at the time.
-- ----------------------------------------------------------------------------
select co.name as company,
       (select count(*)
          from public.sales s
         where s.company_id = co.id
           and s.status = 'confirmed'
           and s.confirmed_at is not null
           and s.created_at is not null
           and s.confirmed_at - s.created_at < interval '2 seconds') as sales_never_drafted,
       (select count(*)
          from public.customer_payments p
         where p.company_id = co.id)                                 as payments_recorded
  from public.companies co
 order by company;
