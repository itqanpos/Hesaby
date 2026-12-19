-- ============================================================================
-- Migration : 202612191610_cashier_denied_backfill.sql
-- Purpose   : Adds the new default denials to cashiers that already exist.
--
-- The trigger in 202612191600 only fills `denied_permissions` when it is
-- empty, so members created before it keep the short old list. This migration
-- unions the new codes in — it only ever ADDS denials, never removes one.
--
-- SCOPE — قرار محمد (تيليجرام 186207841): «شغله بس مش يطبق علي حساب المدير».
-- The backfill touches cashiers ONLY: `role = 'cashier'` is pinned in the
-- WHERE, so owner, admin, manager and inventory_clerk rows are never read into
-- the UPDATE. If a future edit drops that condition the migration must not
-- ship.
--
-- ONE ARRAY, TWO USES: the codes live in a single variable and the same
-- variable feeds both the SET (what gets written) and the WHERE (the guard
-- that makes a re-run a no-op). An earlier version repeated the list twice and
-- the two copies drifted — 'customers.view' was in the guard but not in the
-- SET, so the guard could never go false and the migration was not
-- idempotent. Do not split them again.
--
-- Safe to re-run: after it runs, every cashier satisfies the guard and the
-- UPDATE matches zero rows.
-- Rows touched: company_members with role = 'cashier' and only those.
-- ============================================================================

do $backfill$
declare
  v_codes text[] := array[
    'employees.view',
    'employees.manage',
    'payroll.view',
    'payroll.manage',
    'members.view',
    'members.manage',
    'settings.company',
    'settings.branches',
    'settings.printer',
    'reports.view',
    'reports.sales',
    'reports.inventory',
    'reports.financial',
    'reports.cash',
    'reports.export',
    'inventory.view',
    'inventory.adjust',
    'purchases.view',
    'purchases.create',
    'purchases.confirm',
    'purchases.cancel',
    'payments.record',
    'suppliers.view',
    'suppliers.manage',
    'expenses.view',
    'expenses.manage',
    'accounting.view',
    'accounting.manage',
    'products.view',
    'products.create',
    'products.edit',
    'products.delete',
    'products.manage_units',
    'customers.view',
    'customers.manage',
    'cash.manage_accounts',
    'cash.manage_categories',
    'sales.edit',
    'sales.delete'
  ];
begin
  update public.company_members m
  set denied_permissions = (
    select array_agg(distinct c order by c)
    from unnest(coalesce(m.denied_permissions, '{}'::text[]) || v_codes) as c
  )
  where m.role = 'cashier'
    and not (
      coalesce(m.denied_permissions, '{}'::text[]) @> v_codes
    );
end;
$backfill$;
