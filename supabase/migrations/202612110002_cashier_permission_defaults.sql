-- ============================================================================
-- Migration : 202612110002_cashier_permission_defaults.sql
-- Purpose   : A member created with the cashier role starts with the
--             restricted permission set, whoever creates it.
--
-- Why a trigger and not the app: `company_members.denied_permissions` is a
-- deny-list defaulting to '{}' (everything allowed), and members are created
-- by the `create_employee_user` RPC on the server. A client-side follow-up
-- UPDATE depends on that RPC having committed the row and on the caller's
-- UPDATE policy — on production it silently matched no row and the cashier
-- kept every permission. The trigger runs inside the same statement that
-- creates the member, so there is no window and no policy to satisfy.
--
-- Scope: INSERT, and UPDATE only when the role actually changes to cashier.
-- An owner who deliberately empties a cashier's list later is not fought by
-- the trigger — clearing it is an explicit act, not an oversight.
--
-- Safe to re-run. No column change, no data rewrite. Existing cashiers are
-- covered by supabase/oneoff/20261211_cashier_denied_permissions.sql.
-- ============================================================================

create or replace function public.apply_cashier_permission_defaults()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_defaults text[] := array[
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
