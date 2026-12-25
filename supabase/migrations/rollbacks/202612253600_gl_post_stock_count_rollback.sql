-- ============================================================================
-- rollback: 202612253600_gl_post_stock_count
-- ============================================================================

begin;

drop trigger if exists trg_gl_stock_count on public.stock_count_sessions;
drop function if exists public.trg_gl_stock_count();
drop function if exists public.gl_post_stock_count(uuid);

commit;
