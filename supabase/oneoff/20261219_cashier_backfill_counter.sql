-- ============================================================================
-- Read-only counter for 202612191610_cashier_denied_backfill.sql
-- Purpose: how many members the backfill would change, split by role, before
--          anyone runs it. SELECT only — nothing is written.
--
-- The array below is copied from the migration's single `v_codes` variable, so
-- "will change" here matches exactly the rows the UPDATE would touch.
-- ============================================================================

with codes as (
  select array[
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
  ]::text[] as list
),
scoped as (
  select
    m.role,
    coalesce(m.denied_permissions, '{}'::text[]) @> (select list from codes)
      as already_denied
  from public.company_members m
)
select
  role,
  count(*) as members,
  count(*) filter (where role = 'cashier' and not already_denied)
    as cashiers_will_change,
  count(*) filter (where role = 'cashier' and already_denied)
    as cashiers_unchanged,
  count(*) filter (where role <> 'cashier') as other_roles_untouched
from scoped
group by role
order by role;
