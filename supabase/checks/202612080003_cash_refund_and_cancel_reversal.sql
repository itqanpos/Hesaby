-- ============================================================================
-- Check queries : 202612080003_cash_refund_and_cancel_reversal.sql
--                 (renumbered from 202612080001; the file it guards moved with it)
-- Purpose       : Read-only. Run these BEFORE the migration and keep the
--                 output. Query 1 decides whether the migration can run at
--                 all; the rest show the money the fix would have caught.
-- Nothing here writes anything.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Does cash_transactions.source_type accept a new value?
-- ----------------------------------------------------------------------------
-- The migration inserts movements with source_type = 'sale_return'. If this
-- returns a constraint definition that does not list it, widen the constraint
-- before running the migration (the migration stops and says so).
select c.conname,
       pg_get_constraintdef(c.oid) as definition
  from pg_constraint c
  join pg_class t on t.oid = c.conrelid
  join pg_namespace n on n.oid = t.relnamespace
 where n.nspname = 'public'
   and t.relname = 'cash_transactions'
   and c.contype = 'c'
   and pg_get_constraintdef(c.oid) ilike '%source_type%';


-- ----------------------------------------------------------------------------
-- 2) Columns the migration adds (should all be false before, true after)
-- ----------------------------------------------------------------------------
select column_name
  from information_schema.columns
 where table_schema = 'public'
   and table_name   = 'cash_transactions'
   and column_name in ('sale_return_id', 'reversed_by', 'reversal_of')
 order by column_name;


-- ----------------------------------------------------------------------------
-- 3) Confirmed CASH returns that never wrote a cash movement
-- ----------------------------------------------------------------------------
-- Every row here is money the shopkeeper handed back while the app kept
-- counting it in the drawer. The migration does not rewrite history: this
-- query tells you how much of the past is affected.
select sr.company_id,
       count(*)                                             as returns_without_movement,
       sum(coalesce(sr.total, 0))                           as amount_never_taken_out,
       min(sr.return_date)                                  as first_one,
       max(sr.return_date)                                  as last_one
  from public.sale_returns sr
 where sr.status = 'confirmed'
   and sr.refund_method = 'cash'
   and not exists (
         select 1
           from public.cash_transactions ct
          where ct.source_type = 'sale_return'
            and ct.source_id   = sr.id
       )
 group by sr.company_id
 order by amount_never_taken_out desc;


-- ----------------------------------------------------------------------------
-- 4) Cancelled invoices whose cash movements are still live
-- ----------------------------------------------------------------------------
-- The drawer still holds this money today. After the migration only new
-- cancellations are handled; this shows what is already wrong.
select s.company_id,
       count(distinct s.id)        as cancelled_invoices_with_live_cash,
       sum(ct.amount)              as cash_still_in_drawer
  from public.sales s
  join public.cash_transactions ct
    on ct.source_type = 'sale'
   and ct.source_id   = s.id
 where s.status = 'cancelled'
   and ct.reversed_by is null
 group by s.company_id
 order by cash_still_in_drawer desc;


-- ----------------------------------------------------------------------------
-- 5) Products that already came back more than they were sold
-- ----------------------------------------------------------------------------
-- These are the returns the new ceiling would have refused.
with sold as (
  select si.company_id, si.product_id, sum(si.quantity) as quantity
    from public.sale_items si
    join public.sales s on s.id = si.sale_id
   where s.status = 'confirmed'
   group by si.company_id, si.product_id
),
returned as (
  select sr.company_id, sri.product_id, sum(sri.quantity) as quantity
    from public.sale_return_items sri
    join public.sale_returns sr on sr.id = sri.return_id
   where sr.status = 'confirmed'
   group by sr.company_id, sri.product_id
)
select r.company_id,
       r.product_id,
       coalesce(s.quantity, 0) as sold,
       r.quantity              as returned,
       r.quantity - coalesce(s.quantity, 0) as over_returned
  from returned r
  left join sold s
    on s.company_id = r.company_id
   and s.product_id = r.product_id
 where r.quantity > coalesce(s.quantity, 0)
 order by over_returned desc
 limit 50;


-- ----------------------------------------------------------------------------
-- 6) AFTER the migration: the triggers are in place
-- ----------------------------------------------------------------------------
select t.tgname,
       pg_get_triggerdef(t.oid) as definition
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and c.relname in ('sales', 'sale_returns')
   and not t.tgisinternal
   and t.tgname in (
         'trg_cash_sale_cancel',
         'trg_cash_sale_return_confirm',
         'trg_cash_sale_return_cancel',
         'trg_sale_return_ceiling'
       )
 order by t.tgname;


-- ----------------------------------------------------------------------------
-- 7) AFTER the migration: a smoke test on the next cash return
-- ----------------------------------------------------------------------------
-- Run after confirming one cash return: exactly one `out` movement, linked to
-- the return, and the drawer lower by its amount.
select ct.direction,
       ct.amount,
       ct.source_type,
       ct.source_id,
       ct.reference,
       ct.transaction_date
  from public.cash_transactions ct
 where ct.source_type = 'sale_return'
 order by ct.transaction_date desc
 limit 10;
