-- ============================================================================
-- 202612120045_purchase_returns_rls.sql
--
-- 043 عمل الجدولين، و44 عمل الدالة — بس RLS اتفعّل من غير أي policy، يعني
-- التطبيق مش هيقدر يقرأ ولا يكتب من الـAPI: شاشة «مرتجع شراء» هتطلع فاضية
-- أو تترفض.
--
-- النمط متطابق مع `purchases` / `purchase_items` / `suppliers`:
--   SELECT  → is_company_member(company_id)                       (كل الأعضاء)
--   INSERT  → has_company_role(company_id, owner/admin/manager)   في with_check
--   UPDATE  → نفس الشرط في qual و with_check
--   DELETE  → نفس الشرط في qual
--
-- مرتجع الشراء جانب مشتريات، فمش بناخد `cashier` زي `sale_returns`.
-- البنود بتاخد policy واحدة ALL زي `sale_return_items`.
--
-- الـanon مالوش أي صلاحية على الجدولين، والـauthenticated بياخد الأربع
-- صريح عشان ما نعتمدش على default privileges.
-- ============================================================================

begin;

alter table public.purchase_returns enable row level security;
alter table public.purchase_return_items enable row level security;

-- الصلاحيات الجدولية
revoke all on table public.purchase_returns from anon, public;
revoke all on table public.purchase_return_items from anon, public;

grant select, insert, update, delete on table public.purchase_returns to authenticated;
grant select, insert, update, delete on table public.purchase_return_items to authenticated;

-- ---------------------------------------------------------------------------
-- purchase_returns
-- ---------------------------------------------------------------------------

drop policy if exists purchase_returns_select_company_member on public.purchase_returns;
create policy purchase_returns_select_company_member
  on public.purchase_returns
  for select
  to authenticated
  using (is_company_member(company_id));

drop policy if exists purchase_returns_insert_company_manager on public.purchase_returns;
create policy purchase_returns_insert_company_manager
  on public.purchase_returns
  for insert
  to authenticated
  with check (has_company_role(company_id, array['owner','admin','manager']::text[]));

drop policy if exists purchase_returns_update_company_manager on public.purchase_returns;
create policy purchase_returns_update_company_manager
  on public.purchase_returns
  for update
  to authenticated
  using (has_company_role(company_id, array['owner','admin','manager']::text[]))
  with check (has_company_role(company_id, array['owner','admin','manager']::text[]));

drop policy if exists purchase_returns_delete_company_manager on public.purchase_returns;
create policy purchase_returns_delete_company_manager
  on public.purchase_returns
  for delete
  to authenticated
  using (has_company_role(company_id, array['owner','admin','manager']::text[]));

-- ---------------------------------------------------------------------------
-- purchase_return_items
-- ---------------------------------------------------------------------------

drop policy if exists purchase_return_items_select_company_member on public.purchase_return_items;
create policy purchase_return_items_select_company_member
  on public.purchase_return_items
  for select
  to authenticated
  using (is_company_member(company_id));

drop policy if exists purchase_return_items_modify_company_manager on public.purchase_return_items;
create policy purchase_return_items_modify_company_manager
  on public.purchase_return_items
  for all
  to authenticated
  using (has_company_role(company_id, array['owner','admin','manager']::text[]))
  with check (has_company_role(company_id, array['owner','admin','manager']::text[]));

commit;

-- ---------------------------------------------------------------------------
-- تحقّق بعد التنفيذ (اختياري، شغّله في نفس الجلسة):
--
--   select tablename, policyname, cmd, roles
--     from pg_policies
--    where schemaname = 'public'
--      and tablename in ('purchase_returns','purchase_return_items')
--    order by tablename, cmd;
--
-- المتوقع: 4 policies على purchase_returns و2 على purchase_return_items.
-- ---------------------------------------------------------------------------
