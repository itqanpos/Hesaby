-- ============================================================================
-- فحص: فاتورة بتقول إنها مدفوعة والخزنة مش شايفة الفلوس
-- Check   : sale payments that never reached the cash register
-- Type    : READ ONLY — this file changes nothing. Run it in the Supabase
--           SQL editor and read the result.
-- ============================================================================
--
-- الفكرة: المبلغ المدفوع بيتكتب على الفاتورة (sales.paid_amount) في طلب،
-- والدفعات بتتكتب في sale_payments في طلب تاني. لو التاني فشل، الفاتورة
-- بتفضل "مدفوعة" والخزنة ناقصة، لأن حركة الخزنة بتتولد من sale_payments بس.
--
-- Invariant being checked: for every sale,
--     sales.paid_amount  =  sum(sale_payments.amount)
--
-- Query 1: the rows that break the invariant.
-- ----------------------------------------------------------------------------

with legs as (
  select
    sp.sale_id,
    sum(sp.amount) as legs_total,
    count(*)       as legs_count
  from public.sale_payments sp
  group by sp.sale_id
)
select
  s.company_id,
  s.id                              as sale_id,
  s.invoice_number,
  s.status,
  s.sale_date,
  s.total,
  s.paid_amount,
  coalesce(l.legs_total, 0)         as payment_rows_total,
  coalesce(l.legs_count, 0)         as payment_rows,
  s.paid_amount - coalesce(l.legs_total, 0) as difference,
  case
    when s.paid_amount > 0 and coalesce(l.legs_count, 0) = 0
      then 'no payment row at all'
    when s.paid_amount > coalesce(l.legs_total, 0)
      then 'payment rows short of paid_amount'
    else 'payment rows exceed paid_amount'
  end                               as gap
from public.sales s
left join legs l on l.sale_id = s.id
where s.paid_amount <> coalesce(l.legs_total, 0)
order by s.company_id, s.sale_date;

-- ----------------------------------------------------------------------------
-- Query 2: the same gaps counted per company and per kind, to see the size
-- before repairing anything. Run it on its own.
-- ----------------------------------------------------------------------------

-- with legs as (
--   select sp.sale_id, sum(sp.amount) as legs_total, count(*) as legs_count
--   from public.sale_payments sp
--   group by sp.sale_id
-- )
-- select
--   s.company_id,
--   case
--     when s.paid_amount > 0 and coalesce(l.legs_count, 0) = 0
--       then 'no payment row at all'
--     when s.paid_amount > coalesce(l.legs_total, 0)
--       then 'payment rows short of paid_amount'
--     else 'payment rows exceed paid_amount'
--   end                        as gap,
--   s.status,
--   count(*)                   as sales,
--   sum(s.paid_amount - coalesce(l.legs_total, 0)) as amount_difference
-- from public.sales s
-- left join legs l on l.sale_id = s.id
-- where s.paid_amount <> coalesce(l.legs_total, 0)
-- group by 1, 2, 3
-- order by 1, 2, 3;
