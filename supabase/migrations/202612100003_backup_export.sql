-- Company backup: manual device export, phase 1 (read-only).
--
-- What this migration adds:
--   * backup_registry: the coverage contract. One row per public table the
--     export must consider, with a role (source / derived / excluded) and the
--     reason. A table nobody registered shows up in every exported file as
--     `unregistered_tables`, so an incomplete registry is visible instead of
--     silent.
--   * company_backup_export(uuid): builds the whole company payload in one
--     statement, so the file is one consistent snapshot by construction.
--
-- What it deliberately does not do: no restore, no delete, no table lock, no
-- trigger change, and no row is written anywhere. The function is STABLE, so
-- the database itself refuses any write inside it.
--
-- Keys: invoice numbers are unique per company only, so nothing here keys on
-- one. Rows are ordered by their own id, the manifest indexes tables and row
-- counts, and every key this work defines carries company_id.
--
-- Two different kinds of absence are kept apart, because they mean different
-- things to the person holding the file:
--   * skipped_tables: by design. A derived table is rebuilt from its source, an
--     excluded table (notifications, audit logs) is not company data. Every
--     export has these, so they never read as a problem.
--   * gap_tables: something this user's role, or a table missing from this
--     database, kept out. That is a real hole in the file and the app says so.
--
-- The registry seed below lists the tables the repository's migrations prove.
-- The owner-run catalog check is what finalises the list against the live
-- schema; until then anything company-scoped and unregistered is reported in
-- `unregistered_tables`.

-- ---------------------------------------------------------------------------
-- Coverage registry
-- ---------------------------------------------------------------------------
create table if not exists public.backup_registry (
  table_name       text primary key,
  role             text not null check (role in ('source', 'derived', 'excluded')),
  tenant_column    text,
  order_by         text,
  role_gate        text not null default 'admin' check (role_gate in ('owner', 'admin')),
  derived_columns  text[] not null default '{}',
  reason           text,
  registry_version integer not null default 1
);

comment on table public.backup_registry is
  'Coverage contract for company backups: every public table the export must '
  'consider, and why. Read only by the export function.';

alter table public.backup_registry enable row level security;

-- No policy on purpose: the registry is not user data, and only the definer
-- function below reads it.
revoke all on table public.backup_registry from anon, authenticated;

insert into public.backup_registry
  (table_name, role, tenant_column, order_by, role_gate, derived_columns, reason)
values
  -- Masters and documents: the source of truth a backup has to carry.
  ('branches',            'source', 'company_id', 'id',   'admin', '{}', null),
  ('categories',          'source', 'company_id', 'id',   'admin', '{}', null),
  ('units',               'source', 'company_id', 'id',   'admin', '{}', null),
  ('products',            'source', 'company_id', 'id',   'admin', '{}', null),
  ('product_units',       'source', 'company_id', 'id',   'admin', '{}', null),
  ('customers',           'source', 'company_id', 'id',   'admin', '{balance}',
     'balance is maintained by the sales and payment triggers, so it is stored '
     'but not source of truth'),
  ('suppliers',           'source', 'company_id', 'id',   'admin', '{}', null),
  ('sales',               'source', 'company_id', 'id',   'admin', '{}', null),
  ('sale_items',          'source', 'company_id', 'id',   'admin', '{}', null),
  ('sale_payments',       'source', 'company_id', 'id',   'admin', '{}', null),
  ('sale_returns',        'source', 'company_id', null,   'admin', '{}', null),
  ('sale_return_items',   'source', 'company_id', null,   'admin', '{}', null),
  ('purchases',           'source', 'company_id', 'id',   'admin', '{}', null),
  ('purchase_items',      'source', 'company_id', 'id',   'admin', '{}', null),
  ('stock_movements',     'source', 'company_id', 'id',   'admin', '{}', null),
  ('stock_count_sessions','source', 'company_id', null,   'admin', '{}', null),
  ('stock_count_items',   'source', 'company_id', null,   'admin', '{}', null),
  ('cash_shifts',         'source', 'company_id', null,   'admin', '{}', null),
  ('cash_transactions',   'source', 'company_id', null,   'admin', '{}', null),
  ('branch_members',      'source', 'company_id', 'id',   'admin', '{}', null),
  ('customer_payments',   'source', 'company_id', 'id',   'admin', '{}', null),
  -- Money and HR: an admin who cannot see these rows in the app must not
  -- receive them in a file.
  ('employees',           'source', 'company_id', 'id',   'owner', '{}',
     'HR data, owner only'),
  ('advances',            'source', 'company_id', 'id',   'owner', '{}',
     'HR data, owner only'),
  ('salaries',            'source', 'company_id', 'id',   'owner', '{}',
     'HR data, owner only'),
  ('expenses',            'source', 'company_id', 'id',   'owner', '{}',
     'company money, owner only'),
  ('company_settings',    'source', 'company_id', 'id',   'owner', '{}',
     'company identity and money settings, owner only'),
  -- Derived: rebuilt from the ledger, never restored by copying.
  ('inventory_balances',  'derived', 'company_id', null,  'admin', '{}',
     'derived from stock_movements by a trigger; rebuilt, not copied'),
  -- Excluded, with the reason.
  ('companies',           'excluded', null, null, 'owner', '{}',
     'the tenant row itself, managed by the platform'),
  ('company_members',     'excluded', 'company_id', null, 'owner', '{}',
     'membership and roles, changed through the app, not by a backup'),
  ('notifications',       'excluded', 'company_id', null, 'owner', '{}',
     'transient notifications'),
  ('notification_reads',  'excluded', null, null, 'owner', '{}',
     'transient read receipts'),
  ('device_tokens',       'excluded', null, null, 'owner', '{}',
     'push tokens, device specific'),
  ('audit_logs',          'excluded', null, null, 'owner', '{}',
     'server audit trail')
on conflict (table_name) do nothing;

-- ---------------------------------------------------------------------------
-- Export
-- ---------------------------------------------------------------------------
create or replace function public.company_backup_export(p_company_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_is_owner   boolean;
  v_name       text;
  v_tables     text[] := array[]::text[];
  v_counts     text[] := array[]::text[];
  v_fingerprint text[] := array[]::text[];
  v_skipped    jsonb  := '{}'::jsonb;
  v_gaps       jsonb  := '{}'::jsonb;
  v_rec        record;
  v_result     jsonb;
  v_payload    jsonb;
  v_counts_obj jsonb;
  v_fp_obj     jsonb;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin']) then
    raise exception 'only an owner or admin can export a company backup'
      using errcode = '42501';
  end if;

  v_is_owner := public.has_company_role(p_company_id, array['owner']);

  select c.name into v_name from public.companies c where c.id = p_company_id;
  if v_name is null then
    raise exception 'company not found' using errcode = '22023';
  end if;

  for v_rec in
    select r.table_name, r.role, r.role_gate, r.order_by, r.reason
      from public.backup_registry r
     order by r.table_name
  loop
    if v_rec.role <> 'source' then
      v_skipped := v_skipped || jsonb_build_object(
        v_rec.table_name, coalesce(v_rec.reason, v_rec.role));
      continue;
    end if;

    if v_rec.role_gate = 'owner' and not v_is_owner then
      v_gaps := v_gaps || jsonb_build_object(v_rec.table_name, 'owner only');
      continue;
    end if;

    if to_regclass('public.' || v_rec.table_name) is null then
      v_gaps := v_gaps || jsonb_build_object(
        v_rec.table_name, 'table not present in this database');
      continue;
    end if;

    v_tables := v_tables || format(
      '%L, coalesce((select jsonb_agg(to_jsonb(t)%s) from public.%I t where t.company_id = $1), ''[]''::jsonb)',
      v_rec.table_name,
      case when v_rec.order_by is null then ''
           else format(' order by t.%I', v_rec.order_by) end,
      v_rec.table_name);

    v_counts := v_counts || format(
      '%L, (select count(*) from public.%I t where t.company_id = $1)',
      v_rec.table_name, v_rec.table_name);
  end loop;

  -- Reconciliation anchors, computed from the source tables in the same
  -- statement as the payload, so a later import can be checked by
  -- recomputation instead of by trusting copied totals.
  if to_regclass('public.stock_movements') is not null then
    v_fingerprint := v_fingerprint ||
      ('''stock_movements'', (select jsonb_build_object(''rows'', count(*), '
      '''quantity'', coalesce(sum(m.quantity), 0), '
      '''pairs'', count(distinct (m.branch_id, m.product_id)))
        from public.stock_movements m where m.company_id = $1)')::text;
  end if;
  if to_regclass('public.sales') is not null then
    v_fingerprint := v_fingerprint ||
      ('''sales'', (select jsonb_build_object(''rows'', count(*), '
      '''total'', coalesce(sum(s.total), 0), '
      '''paid'', coalesce(sum(s.paid_amount), 0))
        from public.sales s where s.company_id = $1)')::text;
  end if;
  if to_regclass('public.customers') is not null then
    v_fingerprint := v_fingerprint ||
      ('''customers'', (select jsonb_build_object(''rows'', count(*), '
      '''balance'', coalesce(sum(c.balance), 0))
        from public.customers c where c.company_id = $1)')::text;
  end if;

  -- One statement, one snapshot: the payload, the counts and the fingerprint
  -- all come from the same point in time.
  execute format(
    'select jsonb_build_object('
      '''tables'', jsonb_build_object(%s), '
      '''row_counts'', jsonb_build_object(%s), '
      '''fingerprint'', jsonb_build_object(%s))',
    array_to_string(v_tables, ', '),
    array_to_string(v_counts, ', '),
    array_to_string(v_fingerprint, ', '))
    into v_result
    using p_company_id;

  v_payload    := v_result -> 'tables';
  v_counts_obj := v_result -> 'row_counts';
  v_fp_obj     := v_result -> 'fingerprint';

  return jsonb_build_object(
    'manifest', jsonb_build_object(
      'format_version', 1,
      'registry_version', (select coalesce(max(r.registry_version), 1)
                             from public.backup_registry r),
      'mode', 'single-statement',
      'company_id', p_company_id,
      'company_name', v_name,
      'exported_at', now(),
      'row_counts', v_counts_obj,
      'fingerprint', v_fp_obj,
      'skipped_tables', v_skipped,
      'gap_tables', v_gaps,
      'unregistered_tables', (
        select coalesce(jsonb_agg(x.table_name order by x.table_name), '[]'::jsonb)
          from (
            select distinct col.table_name
              from information_schema.columns col
             where col.table_schema = 'public'
               and col.column_name = 'company_id'
               and not exists (select 1 from public.backup_registry r
                                where r.table_name = col.table_name)
          ) x),
      'derived_columns', (
        select coalesce(jsonb_object_agg(r.table_name, to_jsonb(r.derived_columns)), '{}'::jsonb)
          from public.backup_registry r
         where cardinality(r.derived_columns) > 0)
    ),
    'tables', v_payload
  );
end;
$$;

revoke all on function public.company_backup_export(uuid) from public;
grant execute on function public.company_backup_export(uuid) to authenticated;
