-- ============================================================================
-- rollback: 202612253700_cash_balance_not_negative
-- ============================================================================

begin;

drop trigger if exists zz_cash_transactions_balance_guard on public.cash_transactions;
drop function if exists public.cash_transactions_balance_guard();

commit;
