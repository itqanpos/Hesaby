-- ============================================================================
-- Check queries : 202612060004_sale_payments_atomic_and_cash_on_confirm.sql
-- Purpose       : Read-only. Run these BEFORE the migration and keep the
--                 output: they show what the migration will change in the
--                 cash register.
-- Nothing here writes anything.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Money sitting on draft invoices
-- ----------------------------------------------------------------------------
-- Payment legs recorded on a sale that was never confirmed. Under the old
-- trigger each of these rows already produced a cash movement (query 2). After
-- the migration they produce nothing until the invoice is confirmed.
-- ----------------------------------------------------------------------------
select
  s.id                              as sale_id,
  s.company_id,
  s.invoice_number,
  s.status,
  s.paid_amount,
  count(sp.id)                      as payment_legs,
  sum(sp.amount)                    as legs_total,
  min(sp.created_at)                as first_leg_at
from public.sales s
join public.sale_payments sp on sp.sale_id = s.id
where s.status = 'draft'
group by s.id, s.company_id, s.invoice_number, s.status, s.paid_amount
order by min(sp.created_at) desc;


-- ----------------------------------------------------------------------------
-- 2) Cash movements recorded for an invoice that is still a draft
-- ----------------------------------------------------------------------------
-- These are the movements the old trigger created too early. They stay in the
-- register; review them against the drafts in query 1. Cancelling a draft or
-- confirming it decides what the register should show.
-- ----------------------------------------------------------------------------
select
  ct.id             as cash_transaction_id,
  ct.company_id,
  ct.amount,
  ct.transaction_date,
  ct.source_id      as sale_id,
  s.status          as sale_status,
  s.invoice_number,
  ct.sale_payment_id
from public.cash_transactions ct
join public.sales s on s.id = ct.source_id
where ct.source_type = 'sale'
  and s.status <> 'confirmed'
order by ct.transaction_date desc;


-- ----------------------------------------------------------------------------
-- 3) Confirmed invoices paid with no payment leg at all
-- ----------------------------------------------------------------------------
-- The gap the repair migration (202612060003) closes. After this migration the
-- confirmation writes the missing leg itself, so the list should stop growing.
-- ----------------------------------------------------------------------------
select
  s.id                as sale_id,
  s.company_id,
  s.invoice_number,
  s.confirmed_at,
  s.total,
  s.paid_amount
from public.sales s
where s.status = 'confirmed'
  and s.paid_amount > 0
  and not exists (
    select 1 from public.sale_payments sp where sp.sale_id = s.id
  )
order by s.confirmed_at desc;


-- ----------------------------------------------------------------------------
-- 4) Confirmed invoices where the legs do not add up to paid_amount
-- ----------------------------------------------------------------------------
-- A difference means the register and the invoice disagree about how much
-- money came in. Small differences are rounding; anything larger needs a human.
-- ----------------------------------------------------------------------------
select
  s.id                        as sale_id,
  s.company_id,
  s.invoice_number,
  s.confirmed_at,
  s.paid_amount,
  coalesce(sum(sp.amount), 0) as legs_total,
  s.paid_amount - coalesce(sum(sp.amount), 0) as difference
from public.sales s
left join public.sale_payments sp on sp.sale_id = s.id
where s.status = 'confirmed'
group by s.id, s.company_id, s.invoice_number, s.confirmed_at, s.paid_amount
having abs(s.paid_amount - coalesce(sum(sp.amount), 0)) > 0.01
order by abs(s.paid_amount - coalesce(sum(sp.amount), 0)) desc;


-- ----------------------------------------------------------------------------
-- 5) Payment legs with no cash movement (what the new confirm trigger records)
-- ----------------------------------------------------------------------------
-- Confirmed invoices whose legs never reached the register. If query 5 is
-- empty, the migration changes nothing for the data already in the database.
-- ----------------------------------------------------------------------------
select
  sp.id             as sale_payment_id,
  sp.company_id,
  sp.sale_id,
  s.invoice_number,
  sp.amount,
  sp.payment_method,
  sp.created_at,
  s.confirmed_at
from public.sale_payments sp
join public.sales s on s.id = sp.sale_id
where s.status = 'confirmed'
  and not exists (
    select 1 from public.cash_transactions ct
     where ct.source_type = 'sale'
       and ct.source_id = sp.sale_id
       and ct.amount = sp.amount
  )
order by sp.created_at desc;


-- ============================================================================
-- End of check queries
-- ============================================================================
