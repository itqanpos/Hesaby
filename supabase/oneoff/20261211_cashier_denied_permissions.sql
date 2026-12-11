-- ============================================================================
-- One-off : 20261211_cashier_denied_permissions.sql
-- Run by  : the owner, by hand. NOT a migration — nothing applies this.
--
-- Purpose : company_members.denied_permissions is a deny-list that defaults to
--           '{}', i.e. every member starts with every permission. Give the
--           cashiers that already exist the same restricted starting set the
--           app now applies to new cashiers.
--
-- Safety  : only touches rows whose denied_permissions is still empty, so any
--           permission set an owner already customised is left alone. Nothing
--           is deleted. Re-running it changes nothing after the first run.
--
-- Undo    : update public.company_members
--              set denied_permissions = '{}'
--            where role = 'cashier'
--              and denied_permissions = array[...]::text[];
--           (i.e. the exact array below, per member).
-- ============================================================================

update public.company_members
   set denied_permissions = array[
         'payroll.view',
         'payroll.manage',
         'employees.manage',
         'members.view',
         'members.manage',
         'settings.company',
         'settings.branches',
         'reports.financial',
         'reports.export',
         'customers.manage',
         'cash.manage_accounts'
       ]::text[],
       updated_at = now()
 where role = 'cashier'
   and (denied_permissions is null or cardinality(denied_permissions) = 0);

-- How many cashiers were touched, and who is still fully unrestricted.
select id, user_id, role, denied_permissions
  from public.company_members
 where role = 'cashier'
 order by created_at;
