-- ============================================================================
-- Migration : 202612191610_cashier_denied_backfill.sql
-- Purpose   : Adds the new default denials to cashiers that already exist.
--
-- The trigger in 202612191600 only fills `denied_permissions` when it is
-- empty, so members created before it keep the short old list. This migration
-- unions the new codes in — it only ever ADDS denials, never removes one, so
-- a manager who re-enabled something by hand for a member keeps that choice
-- only if the code is not in the list below.
--
-- Safe to re-run (the WHERE skips rows that already contain every code).
--
-- SCOPE — قرار محمد (تيليجرام 186207841): «شغله بس مش يطبق علي حساب المدير».
-- The backfill touches cashiers ONLY. The WHERE clause pins
-- `role = 'cashier'` as its first condition, so owner, admin, manager and
-- inventory_clerk rows are never read into the UPDATE at all. If a future
-- edit drops that condition the migration must not ship.
--
-- Rows touched: company_members with role = 'cashier' and only those.
-- ============================================================================

update public.company_members m
set denied_permissions = (
  select array_agg(distinct code order by code)
  from unnest(
    coalesce(m.denied_permissions, '{}'::text[]) || array[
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
      'customers.manage',
      'customers.view',
      'cash.manage_accounts',
      'cash.manage_categories',
      'sales.edit',
      'sales.delete'
    ]::text[]
  ) as code
)
where m.role = 'cashier'
  and not (
    coalesce(m.denied_permissions, '{}'::text[]) @> array[
      'employees.view',
      'payroll.view',
      'members.view',
      'settings.company',
      'settings.printer',
      'reports.view',
      'reports.export',
      'inventory.view',
      'purchases.view',
      'payments.record',
      'suppliers.view',
      'expenses.view',
      'accounting.view',
      'products.view',
      'products.edit',
      'customers.view',
      'customers.manage',
      'cash.manage_accounts',
      'sales.edit'
    ]::text[]
  );
