-- ============================================================================
-- Migration : 202612191600_cashier_defaults_scope.sql
-- Purpose   : A cashier's default deny-list now covers every screen outside
--             the cashier's actual day: POS, invoices, returns, cash/shift and
--             the product catalogue for search.
--
-- Why: the app hides a sidebar item, blocks its route and drops its buttons
-- based on `denied_permissions` alone (single source of truth). That only
-- works if a cashier's default list is complete — the old list left
-- inventory, purchases, suppliers, expenses, accounting, reports and the team
-- page open.
--
-- Safe to re-run: `create or replace` of the trigger function only, no column
-- change. Existing cashiers are covered by the separate data migration
-- 202612191610_cashier_denied_backfill.sql.
--
-- The body below is the one in this repo. Before applying, confirm the live
-- definition matches:
--   select pg_get_functiondef('public.apply_cashier_permission_defaults'::regproc);
-- ============================================================================

create or replace function public.apply_cashier_permission_defaults()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_defaults text[] := array[
    -- الفريق والرواتب
    'employees.view',
    'employees.manage',
    'payroll.view',
    'payroll.manage',
    'members.view',
    'members.manage',
    -- الإعدادات
    'settings.company',
    'settings.branches',
    'settings.printer',
    -- التقارير
    'reports.view',
    'reports.sales',
    'reports.inventory',
    'reports.financial',
    'reports.cash',
    'reports.export',
    -- المخزون والمشتريات والموردين
    'inventory.view',
    'inventory.adjust',
    'purchases.view',
    'purchases.create',
    'purchases.confirm',
    'purchases.cancel',
    'payments.record',
    'suppliers.view',
    'suppliers.manage',
    -- المصروفات والمحاسبة
    'expenses.view',
    'expenses.manage',
    'accounting.view',
    'accounting.manage',
    -- الأصناف: بحث من نقطة البيع بس
    'products.view',
    'products.create',
    'products.edit',
    'products.delete',
    'products.manage_units',
    -- العملاء
    'customers.view',
    'customers.manage',
    -- الخزنة: وردية بس
    'cash.manage_accounts',
    'cash.manage_categories',
    -- الفواتير: إنشاء وطباعة وإلغاء فاتورته (قرار 2026-12-14)،
    -- مفيش تعديل بنود ولا حذف
    'sales.edit',
    'sales.delete'
  ];
begin
  if new.role <> 'cashier' then
    return new;
  end if;

  if tg_op = 'UPDATE' and new.role is not distinct from old.role then
    return new;
  end if;

  if new.denied_permissions is null
     or cardinality(new.denied_permissions) = 0 then
    new.denied_permissions := v_defaults;
  end if;

  return new;
end;
$$;

comment on function public.apply_cashier_permission_defaults() is
  'BEFORE INSERT/role-change: gives a new cashier the restricted permission set when denied_permissions is empty. SECURITY DEFINER.';

drop trigger if exists trg_company_members_cashier_defaults
  on public.company_members;

create trigger trg_company_members_cashier_defaults
before insert or update on public.company_members
for each row
execute function public.apply_cashier_permission_defaults();
