-- ============================================================================
-- Repair : confirmed sales whose paid amount never became a payment row
-- ============================================================================
--
-- How the gap happens
-- -------------------
-- The invoice and its payment legs are written by two separate requests:
--   1. create_sale_draft (or create_offline_sale) sets sales.paid_amount;
--   2. the cash feature inserts the sale_payments legs.
-- The cash register only moves on a sale_payments insert
-- (trg_cash_sale_payment_insert), so a failure between the two requests
-- leaves an invoice that says it was paid while the till never saw the money.
-- create_offline_sale can also land here on its own: it records paid_amount
-- and only inserts a leg when a payment_method was supplied.
--
-- What this migration does
-- ------------------------
-- For CONFIRMED sales only, where paid_amount > 0 and the sale has no
-- sale_payments row at all, insert one cash leg for the full paid amount.
-- That is the same default the 202610270001 backfill used: the money is
-- somewhere in the business, and cash is the assumed default. The insert
-- fires trg_cash_sale_payment_insert, so the cash register picks it up.
--
-- What it deliberately does not do
-- --------------------------------
--   * Drafts are left alone. Whether a deposit taken on a draft should sit in
--     the till yet is a business decision, not a data repair.
--   * Sales whose legs exist but sum to less than paid_amount, or more, are
--     left alone. Those need a human to look at the till, and guessing could
--     record money twice.
--   * Nothing is deleted or updated. Only missing legs are inserted.
--
-- Safe to run twice: the `not exists` guard makes a second run a no-op.
-- ============================================================================

insert into public.sale_payments (
  company_id,
  sale_id,
  amount,
  payment_method,
  notes,
  created_at
)
select
  s.company_id,
  s.id,
  round(s.paid_amount, 2),
  'cash',
  'إصلاح: دفعة بيع مفقودة (الفاتورة كانت مسجّلة مدفوعة بدون حركة دفع)',
  coalesce(s.confirmed_at, s.sale_date, s.created_at)
from public.sales s
where s.status = 'confirmed'
  and s.paid_amount > 0
  and round(s.paid_amount, 2) > 0
  and not exists (
    select 1
    from public.sale_payments sp
    where sp.sale_id = s.id
  );

-- ----------------------------------------------------------------------------
-- After running, confirm the invariant holds (should return no rows):
--
--   select s.id, s.paid_amount, coalesce(sum(sp.amount), 0) as legs
--   from public.sales s
--   left join public.sale_payments sp on sp.sale_id = s.id
--   group by s.id, s.paid_amount
--   having s.paid_amount <> coalesce(sum(sp.amount), 0);
--
-- Full detail: supabase/checks/202612060003_sale_payment_gaps.sql
-- ----------------------------------------------------------------------------
