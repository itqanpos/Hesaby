-- ============================================================================
-- Read-only counter for 202612191610_cashier_denied_backfill.sql
-- Purpose: how many members the backfill would change, split by role, before
--          anyone runs it. SELECT only — nothing is written.
--
-- The array below is the SAME guard array as the migration's WHERE clause, so
-- "will change" here matches exactly the rows the UPDATE would touch.
-- ============================================================================

select
  m.role,
  count(*) as members,
  count(*) filter (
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
      )
  ) as cashiers_will_change,
  count(*) filter (
    where m.role = 'cashier'
      and (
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
      )
  ) as cashiers_unchanged,
  count(*) filter (where m.role <> 'cashier') as other_roles_untouched
from public.company_members m
group by m.role
order by m.role;
