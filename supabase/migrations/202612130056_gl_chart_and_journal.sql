-- ============================================================================
-- Migration : 202612130056_gl_chart_and_journal.sql
-- Purpose   : First slice of the accounting module: a chart of accounts and a
--             journal that cannot hold an unbalanced entry.
--
-- NOT EXECUTED. This file is on a local branch only; nothing here has run on
-- any database.
--
-- Why new tables and not the existing `accounts` / `journal_entries`
--   Production already carries `public.accounts`, `public.journal_entries`,
--   `public.transactions`, `public.invoices` and `public.parties`. They are
--   scaffolding from an earlier data model: they key on `tenant_id` (this app
--   has no tenants table in use, it has `companies`), `journal_entries` keeps
--   its lines in a `jsonb` blob with no per-account rows, and no application
--   code reads or writes any of them. Reusing them would mean either a second
--   tenancy model or a rewrite of tables that other unknown code may touch.
--   These three tables are company-scoped, reference `companies` and
--   `cash_accounts`, and are named `gl_*` so nothing can mistake them for the
--   old scaffolding.
--
-- What this creates
--   1. `gl_accounts`       the chart: code, name, kind, normal side, parent,
--                          and an optional link to a `cash_accounts` row.
--   2. `gl_journal_entries` one row per document posted, with the source
--                          document on it so the same sale cannot post twice.
--   3. `gl_journal_lines`  one row per account movement, debit or credit.
--   4. A deferred constraint trigger: a posted entry whose lines do not
--                          balance cannot be committed, whatever wrote it.
--   5. `gl_seed_default_chart(company_id)` — the starting chart, idempotent.
--   6. `gl_post_entry(...)` — the only write path: validates the balance,
--                          the company membership and the idempotency key,
--                          then inserts the entry and its lines.
--
-- What this does not do
--   * It posts nothing. No sale, purchase, payment or expense is hooked up.
--   * It creates no opening balances and touches no historical document.
--   * It does not compute cost of goods sold. `5101` exists in the chart but
--     nothing writes to it yet.
--
-- Safe to run more than once.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) Chart of accounts
-- ---------------------------------------------------------------------------

create table if not exists public.gl_accounts (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  code text not null,
  name text not null,
  kind text not null check (kind in ('asset', 'liability', 'equity', 'revenue', 'expense')),
  -- A contra account (e.g. «خصم مسموح به» under revenue) is debit-normal, so
  -- the normal side cannot be derived from `kind` alone.
  normal_side text not null check (normal_side in ('debit', 'credit')),
  parent_id uuid references public.gl_accounts(id) on delete restrict,
  -- A grouping account takes no lines; only leaves are postable.
  is_postable boolean not null default true,
  is_active boolean not null default true,
  -- Links a drawer/bank row to the GL account that represents it, so a cash
  -- movement and its journal line point at the same thing.
  cash_account_id uuid references public.cash_accounts(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint gl_accounts_company_code_key unique (company_id, code),
  constraint gl_accounts_code_not_blank check (btrim(code) <> ''),
  constraint gl_accounts_name_not_blank check (btrim(name) <> '')
);

create index if not exists gl_accounts_company_idx
  on public.gl_accounts (company_id, code);

-- One cash account maps to one GL account.
create unique index if not exists gl_accounts_cash_account_key
  on public.gl_accounts (cash_account_id)
  where cash_account_id is not null;

-- ---------------------------------------------------------------------------
-- 2) Journal entries
-- ---------------------------------------------------------------------------

create table if not exists public.gl_journal_entries (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  entry_no bigint not null,
  entry_date timestamptz not null,
  memo text,
  source_type text not null check (source_type in (
    'sale', 'sale_return', 'purchase', 'purchase_return',
    'customer_payment', 'supplier_payment', 'expense', 'payroll',
    'stock_adjustment', 'opening', 'manual'
  )),
  source_id uuid,
  status text not null default 'posted' check (status in ('draft', 'posted', 'reversed')),
  reversal_of uuid references public.gl_journal_entries(id),
  reversed_by uuid references public.gl_journal_entries(id),
  created_by uuid,
  created_at timestamptz not null default now(),
  constraint gl_journal_entries_company_no_key unique (company_id, entry_no),
  constraint gl_journal_entries_memo_length check (memo is null or char_length(memo) <= 500)
);

-- One entry per source document. A reversal is a second entry that points at
-- the first, so it is excluded from the uniqueness rule.
create unique index if not exists gl_journal_entries_source_key
  on public.gl_journal_entries (company_id, source_type, source_id)
  where source_id is not null and reversal_of is null;

create index if not exists gl_journal_entries_company_date_idx
  on public.gl_journal_entries (company_id, entry_date desc);

-- ---------------------------------------------------------------------------
-- 3) Journal lines
-- ---------------------------------------------------------------------------

create table if not exists public.gl_journal_lines (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references public.gl_journal_entries(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  line_no int not null,
  account_id uuid not null references public.gl_accounts(id) on delete restrict,
  debit numeric(15,4) not null default 0,
  credit numeric(15,4) not null default 0,
  memo text,
  created_at timestamptz not null default now(),
  constraint gl_journal_lines_entry_line_key unique (entry_id, line_no),
  constraint gl_journal_lines_debit_non_negative check (debit >= 0),
  constraint gl_journal_lines_credit_non_negative check (credit >= 0),
  -- A line moves one side of one account. A zero line, or a line that is both
  -- a debit and a credit, is always a bug in the caller.
  constraint gl_journal_lines_one_side check (
    (debit > 0 and credit = 0) or (credit > 0 and debit = 0)
  )
);

create index if not exists gl_journal_lines_entry_idx
  on public.gl_journal_lines (entry_id);
create index if not exists gl_journal_lines_account_idx
  on public.gl_journal_lines (company_id, account_id);

-- ---------------------------------------------------------------------------
-- 4) The balance rule, enforced by the database
-- ---------------------------------------------------------------------------

-- A line must belong to the same company as its entry, and to a postable,
-- active account of that company. A trigger rather than a plain foreign key
-- because the rule spans three rows.
create or replace function public.gl_check_line_company()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_entry_company uuid;
  v_account public.gl_accounts%rowtype;
begin
  select company_id into v_entry_company
    from public.gl_journal_entries
   where id = new.entry_id;

  if v_entry_company is null then
    raise exception 'GL line % has no entry', new.id using errcode = '23503';
  end if;
  if new.company_id <> v_entry_company then
    raise exception 'GL line company % does not match its entry company %',
      new.company_id, v_entry_company using errcode = '23514';
  end if;

  select * into v_account from public.gl_accounts where id = new.account_id;
  if v_account.id is null then
    raise exception 'GL account % does not exist', new.account_id using errcode = '23503';
  end if;
  if v_account.company_id <> new.company_id then
    raise exception 'GL account % belongs to another company', v_account.code
      using errcode = '23514';
  end if;
  if not v_account.is_postable then
    raise exception 'GL account % is a grouping account and takes no lines',
      v_account.code using errcode = '23514';
  end if;
  if not v_account.is_active then
    raise exception 'GL account % is inactive', v_account.code
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

drop trigger if exists gl_journal_lines_check_company on public.gl_journal_lines;
create trigger gl_journal_lines_check_company
  before insert or update on public.gl_journal_lines
  for each row execute function public.gl_check_line_company();

-- The balance rule. Deferred, so a caller can insert the debits and the
-- credits of one entry in any order inside one transaction; the check runs at
-- commit and a posted entry that does not balance is refused.
create or replace function public.gl_check_entry_balanced()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_entry_id uuid := coalesce(new.entry_id, old.entry_id);
  v_status text;
  v_debit numeric(15,4);
  v_credit numeric(15,4);
  v_lines int;
begin
  select status into v_status
    from public.gl_journal_entries
   where id = v_entry_id;

  -- The entry itself was deleted (cascade): nothing to check.
  if v_status is null then
    return null;
  end if;
  if v_status <> 'posted' then
    return null;
  end if;

  select coalesce(sum(debit), 0), coalesce(sum(credit), 0), count(*)
    into v_debit, v_credit, v_lines
    from public.gl_journal_lines
   where entry_id = v_entry_id;

  if v_lines = 0 then
    raise exception 'GL entry % is posted with no lines', v_entry_id
      using errcode = '23514';
  end if;
  if v_debit <> v_credit then
    raise exception 'GL entry % does not balance: debit % <> credit %',
      v_entry_id, v_debit, v_credit using errcode = '23514';
  end if;
  if v_debit = 0 then
    raise exception 'GL entry % has no value', v_entry_id using errcode = '23514';
  end if;

  return null;
end;
$function$;

drop trigger if exists gl_journal_lines_balanced on public.gl_journal_lines;
create constraint trigger gl_journal_lines_balanced
  after insert or update or delete on public.gl_journal_lines
  deferrable initially deferred
  for each row execute function public.gl_check_entry_balanced();

-- ---------------------------------------------------------------------------
-- 5) The starting chart
-- ---------------------------------------------------------------------------

create or replace function public.gl_seed_default_chart(p_company_id uuid)
returns int
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_inserted int := 0;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  insert into public.gl_accounts (company_id, code, name, kind, normal_side)
  values
    (p_company_id, '1101', 'النقدية بالخزنة',              'asset',     'debit'),
    (p_company_id, '1102', 'النقدية بالبنوك',              'asset',     'debit'),
    (p_company_id, '1201', 'العملاء',                      'asset',     'debit'),
    (p_company_id, '1301', 'المخزون',                      'asset',     'debit'),
    (p_company_id, '2101', 'ضريبة القيمة المضافة المستحقة', 'liability', 'credit'),
    (p_company_id, '2201', 'الموردون',                     'liability', 'credit'),
    (p_company_id, '2301', 'رواتب مستحقة',                 'liability', 'credit'),
    (p_company_id, '3101', 'رأس المال',                    'equity',    'credit'),
    (p_company_id, '3201', 'الأرباح المحتجزة',             'equity',    'credit'),
    (p_company_id, '4101', 'إيرادات المبيعات',             'revenue',   'credit'),
    (p_company_id, '4102', 'خصم مسموح به',                 'revenue',   'debit'),
    (p_company_id, '4201', 'إيرادات أخرى',                 'revenue',   'credit'),
    (p_company_id, '5101', 'تكلفة المبيعات',               'expense',   'debit'),
    (p_company_id, '5201', 'مصروفات عمومية',               'expense',   'debit'),
    (p_company_id, '5301', 'الرواتب والأجور',              'expense',   'debit'),
    (p_company_id, '5401', 'فروق تقريب',                   'expense',   'debit')
  on conflict (company_id, code) do nothing;

  get diagnostics v_inserted = row_count;
  return v_inserted;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 6) The only write path
-- ---------------------------------------------------------------------------

-- p_lines: [{"account": "1101", "debit": 115.00, "credit": 0, "memo": null}, ...]
--
-- Refuses an entry that does not balance, a line that touches a grouping or
-- inactive account, and a second posting of the same source document. Returns
-- the existing entry id when the same source is posted again, so a retry is
-- safe.
create or replace function public.gl_post_entry(
  p_company_id uuid,
  p_entry_date timestamptz,
  p_source_type text,
  p_source_id uuid,
  p_lines jsonb,
  p_memo text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_existing uuid;
  v_entry_id uuid;
  v_entry_no bigint;
  v_debit numeric(15,4) := 0;
  v_credit numeric(15,4) := 0;
  v_line jsonb;
  v_i int := 0;
  v_account public.gl_accounts%rowtype;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_source_id is not null then
    select id into v_existing
      from public.gl_journal_entries
     where company_id = p_company_id
       and source_type = p_source_type
       and source_id = p_source_id
       and reversal_of is null;
    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'A journal entry needs at least one line' using errcode = '22023';
  end if;

  -- One entry number per company, allocated under a lock so two concurrent
  -- postings cannot take the same number.
  perform pg_advisory_xact_lock(hashtext('gl_entry_no:' || p_company_id::text));
  select coalesce(max(entry_no), 0) + 1 into v_entry_no
    from public.gl_journal_entries where company_id = p_company_id;

  insert into public.gl_journal_entries
    (company_id, entry_no, entry_date, memo, source_type, source_id, status, created_by)
  values
    (p_company_id, v_entry_no, p_entry_date, p_memo, p_source_type, p_source_id,
     'posted', auth.uid())
  returning id into v_entry_id;

  for v_line in select * from jsonb_array_elements(p_lines) loop
    v_i := v_i + 1;

    select * into v_account
      from public.gl_accounts
     where company_id = p_company_id
       and code = (v_line ->> 'account');
    if v_account.id is null then
      raise exception 'GL account % does not exist for this company',
        (v_line ->> 'account') using errcode = '23503';
    end if;

    insert into public.gl_journal_lines
      (entry_id, company_id, line_no, account_id, debit, credit, memo)
    values (
      v_entry_id, p_company_id, v_i, v_account.id,
      coalesce((v_line ->> 'debit')::numeric, 0),
      coalesce((v_line ->> 'credit')::numeric, 0),
      v_line ->> 'memo'
    );

    v_debit := v_debit + coalesce((v_line ->> 'debit')::numeric, 0);
    v_credit := v_credit + coalesce((v_line ->> 'credit')::numeric, 0);
  end loop;

  -- Checked here as well as by the deferred trigger, so the caller gets a
  -- readable message instead of a constraint failure at commit.
  if v_debit <> v_credit then
    raise exception 'Journal entry does not balance: debit % <> credit %',
      v_debit, v_credit using errcode = '23514';
  end if;

  return v_entry_id;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 7) Access
-- ---------------------------------------------------------------------------

alter table public.gl_accounts enable row level security;
alter table public.gl_journal_entries enable row level security;
alter table public.gl_journal_lines enable row level security;

drop policy if exists gl_accounts_read on public.gl_accounts;
create policy gl_accounts_read on public.gl_accounts
  for select to authenticated
  using (public.is_company_member(company_id));

drop policy if exists gl_journal_entries_read on public.gl_journal_entries;
create policy gl_journal_entries_read on public.gl_journal_entries
  for select to authenticated
  using (public.is_company_member(company_id));

drop policy if exists gl_journal_lines_read on public.gl_journal_lines;
create policy gl_journal_lines_read on public.gl_journal_lines
  for select to authenticated
  using (public.is_company_member(company_id));

-- No insert/update/delete policies: the tables are written only through
-- gl_post_entry and gl_seed_default_chart, both security definer with their
-- own membership check.
revoke all on table public.gl_accounts from public, anon, authenticated;
revoke all on table public.gl_journal_entries from public, anon, authenticated;
revoke all on table public.gl_journal_lines from public, anon, authenticated;
grant select on table public.gl_accounts to authenticated;
grant select on table public.gl_journal_entries to authenticated;
grant select on table public.gl_journal_lines to authenticated;

revoke all on function public.gl_seed_default_chart(uuid) from public, anon;
revoke all on function public.gl_post_entry(uuid, timestamptz, text, uuid, jsonb, text) from public, anon;
grant execute on function public.gl_seed_default_chart(uuid) to authenticated;
grant execute on function public.gl_post_entry(uuid, timestamptz, text, uuid, jsonb, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 8) Checks
-- ---------------------------------------------------------------------------

do $$
declare
  v_tables int;
  v_policies int;
  v_anon_grants int;
begin
  select count(*) into v_tables
    from information_schema.tables
   where table_schema = 'public'
     and table_name in ('gl_accounts', 'gl_journal_entries', 'gl_journal_lines');
  if v_tables <> 3 then
    raise exception 'expected 3 gl tables, found %', v_tables;
  end if;

  select count(*) into v_policies
    from pg_policies
   where schemaname = 'public'
     and tablename in ('gl_accounts', 'gl_journal_entries', 'gl_journal_lines')
     and cmd = 'SELECT';
  if v_policies <> 3 then
    raise exception 'expected 3 read policies, found %', v_policies;
  end if;

  select count(*) into v_anon_grants
    from information_schema.role_table_grants
   where table_schema = 'public'
     and table_name in ('gl_accounts', 'gl_journal_entries', 'gl_journal_lines')
     and grantee = 'anon';
  if v_anon_grants <> 0 then
    raise exception 'anon still holds % grants on the gl tables', v_anon_grants;
  end if;

  raise notice 'gl chart and journal checks passed';
end $$;

commit;
