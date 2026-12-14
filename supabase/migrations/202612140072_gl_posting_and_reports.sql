-- ============================================================================
-- Migration : 202612140072_gl_posting_and_reports.sql
-- Purpose   : Slice 1 of accounting that actually runs: post the documents the
--             app already produces into the journal created by
--             202612140071, and read the statements out of it.
--
-- NOT EXECUTED. Nothing here has run on any database.
--
-- Builds on 202612140071_gl_chart_and_journal.sql:
--   gl_accounts, gl_journal_entries, gl_journal_lines, gl_seed_default_chart,
--   gl_post_entry (the client-facing writer, membership checked).
--
-- What this file adds
--   1. Fiscal year per company (company_settings.fiscal_year_start_month,
--      default 1 = January).
--   2. A party on a journal line (customer / supplier / employee), so the
--      receivable and payable control accounts break down per party.
--   3. Two more chart accounts and the link between a cash drawer/bank row and
--      the GL account that holds it.
--   4. The posting rules: sale, sale return, purchase, expense, customer
--      payment, supplier payment, payroll. One function per document, all
--      writing through one internal poster.
--   5. Triggers on the documents, so the entry appears with the document.
--   6. Reversal instead of deletion.
--   7. Trial balance, balance sheet, income statement, as SQL functions.
--   8. Chart maintenance and the fiscal year setter.
--   9. An opt-in backfill for documents that already exist.
--
-- What this file does not do
--   * It posts nothing on its own: gl_backfill_company is the only call that
--     touches existing documents, and it is per company.
--   * It does not close a fiscal year. The balance sheet shows prior-year
--     profit as an unclosed balance, labelled as such.
--   * No cost centres, budgets or multi-currency.
--
-- Safe to run more than once.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) Fiscal year per company
-- ---------------------------------------------------------------------------

alter table public.company_settings
  add column if not exists fiscal_year_start_month smallint not null default 1;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'company_settings_fiscal_month_check'
  ) then
    alter table public.company_settings
      add constraint company_settings_fiscal_month_check
      check (fiscal_year_start_month between 1 and 12);
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 2) A party on a journal line
-- ---------------------------------------------------------------------------

alter table public.gl_journal_lines add column if not exists party_type text;
alter table public.gl_journal_lines add column if not exists party_id uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'gl_journal_lines_party_check'
  ) then
    alter table public.gl_journal_lines
      add constraint gl_journal_lines_party_check
      check (
        (party_type is null and party_id is null)
        or (party_type in ('customer', 'supplier', 'employee') and party_id is not null)
      );
  end if;
end $$;

create index if not exists gl_journal_lines_party_idx
  on public.gl_journal_lines (company_id, party_type, party_id)
  where party_id is not null;

-- ---------------------------------------------------------------------------
-- 3) Chart additions and the cash-account link
-- ---------------------------------------------------------------------------

-- 1401: VAT paid on purchases, kept apart from 2101 (VAT collected on sales)
-- so both sides of the tax can be read separately.
-- 1302: stock count differences.
create or replace function public.gl_seed_extra_accounts(p_company_id uuid)
returns int
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_inserted int := 0;
begin
  insert into public.gl_accounts (company_id, code, name, kind, normal_side)
  values
    (p_company_id, '1401', 'ضريبة القيمة المضافة (مدين)', 'asset',   'debit'),
    (p_company_id, '1302', 'فروق الجرد',                   'expense', 'debit')
  on conflict (company_id, code) do nothing;

  get diagnostics v_inserted = row_count;
  return v_inserted;
end;
$function$;

-- Links each drawer/bank row of a company to the GL account that holds it:
-- cash to 1101, everything else (card, bank, InstaPay, other) to 1102.
create or replace function public.gl_link_cash_accounts(p_company_id uuid)
returns int
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_linked int := 0;
  v_cash   uuid;
  v_bank   uuid;
begin
  select id into v_cash from public.gl_accounts
   where company_id = p_company_id and code = '1101';
  select id into v_bank from public.gl_accounts
   where company_id = p_company_id and code = '1102';

  if v_cash is null and v_bank is null then
    return 0;
  end if;

  update public.gl_accounts g
     set cash_account_id = ca.id
    from public.cash_accounts ca
   where ca.company_id = p_company_id
     and g.company_id = p_company_id
     and g.cash_account_id is null
     and (
       (ca.type = 'cash' and g.id = v_cash)
       or (ca.type <> 'cash' and g.id = v_bank)
     );
  get diagnostics v_linked = row_count;
  return v_linked;
end;
$function$;

-- The GL account code money paid by p_method lands in.
create or replace function public.gl_cash_code_for_method(
  p_company_id uuid,
  p_method text
)
returns text
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_type     text;
  v_cash_row uuid;
  v_code     text;
begin
  v_type := public.cash_method_to_account_type(coalesce(p_method, 'cash'));
  v_cash_row := public.cash_default_account_id(p_company_id, v_type);

  if v_cash_row is not null then
    select code into v_code
      from public.gl_accounts
     where company_id = p_company_id
       and cash_account_id = v_cash_row;
    if v_code is not null then
      return v_code;
    end if;
  end if;

  if v_type = 'cash' then
    return '1101';
  end if;
  return '1102';
end;
$function$;

-- ---------------------------------------------------------------------------
-- 4) One internal poster, and the client-facing writers on top of it
-- ---------------------------------------------------------------------------

-- The body of gl_post_entry without the membership check, for the triggers:
-- a document posted by a cashier must land even though the trigger runs as
-- definer. Everything else is the same: idempotent on the source document,
-- one entry number per company under a lock, balanced or refused.
--
-- A line whose debit and credit are both zero is skipped, so a posting rule
-- can list every possible line and let this drop the ones that do not apply.
create or replace function public._gl_post_entry_core(
  p_company_id uuid,
  p_entry_date timestamptz,
  p_source_type text,
  p_source_id uuid,
  p_lines jsonb,
  p_memo text default null,
  p_reversal_of uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_existing  uuid;
  v_entry_id  uuid;
  v_entry_no  bigint;
  v_debit     numeric(15,4) := 0;
  v_credit    numeric(15,4) := 0;
  v_line      jsonb;
  v_i         int := 0;
  v_d         numeric(15,4);
  v_c         numeric(15,4);
  v_account   public.gl_accounts%rowtype;
begin
  if p_source_id is not null and p_reversal_of is null then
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

  perform pg_advisory_xact_lock(hashtext('gl_entry_no:' || p_company_id::text));
  select coalesce(max(entry_no), 0) + 1 into v_entry_no
    from public.gl_journal_entries where company_id = p_company_id;

  insert into public.gl_journal_entries
    (company_id, entry_no, entry_date, memo, source_type, source_id, status,
     reversal_of, created_by)
  values
    (p_company_id, v_entry_no, p_entry_date, left(p_memo, 500), p_source_type,
     p_source_id, 'posted', p_reversal_of, auth.uid())
  returning id into v_entry_id;

  for v_line in select * from jsonb_array_elements(p_lines) loop
    v_d := coalesce((v_line ->> 'debit')::numeric, 0);
    v_c := coalesce((v_line ->> 'credit')::numeric, 0);

    if v_d = 0 and v_c = 0 then
      continue;
    end if;
    if v_d < 0 or v_c < 0 then
      raise exception 'A journal line cannot carry a negative amount (%)',
        v_line using errcode = '23514';
    end if;
    if v_d > 0 and v_c > 0 then
      raise exception 'A journal line moves one side only (%)', v_line
        using errcode = '23514';
    end if;

    select * into v_account
      from public.gl_accounts
     where company_id = p_company_id
       and code = (v_line ->> 'account');
    if v_account.id is null then
      raise exception 'GL account % does not exist for this company',
        (v_line ->> 'account') using errcode = '23503';
    end if;

    v_i := v_i + 1;
    insert into public.gl_journal_lines
      (entry_id, company_id, line_no, account_id, debit, credit, memo,
       party_type, party_id)
    values (
      v_entry_id, p_company_id, v_i, v_account.id, v_d, v_c,
      v_line ->> 'memo',
      v_line ->> 'party_type',
      (v_line ->> 'party_id')::uuid
    );

    v_debit := v_debit + v_d;
    v_credit := v_credit + v_c;
  end loop;

  if v_i = 0 then
    raise exception 'A journal entry needs at least one line with a value'
      using errcode = '22023';
  end if;
  if v_debit <> v_credit then
    raise exception 'Journal entry does not balance: debit % <> credit %',
      v_debit, v_credit using errcode = '23514';
  end if;

  return v_entry_id;
end;
$function$;

-- The client-facing writer keeps the membership check of 056 and delegates.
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
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  return public._gl_post_entry_core(
    p_company_id, p_entry_date, p_source_type, p_source_id, p_lines, p_memo, null
  );
end;
$function$;

-- A manual entry. The client sends a uuid it generated once, so a retry after
-- a dropped connection returns the same entry instead of posting twice.
create or replace function public.gl_post_manual_entry(
  p_company_id uuid,
  p_entry_date timestamptz,
  p_memo text,
  p_lines jsonb,
  p_client_uuid uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  if p_client_uuid is null then
    raise exception 'A manual entry needs a client uuid' using errcode = '22023';
  end if;
  return public._gl_post_entry_core(
    p_company_id, p_entry_date, 'manual', p_client_uuid, p_lines, p_memo, null
  );
end;
$function$;

-- Mirrors one entry and links the two. Nothing is ever deleted from the
-- journal: a cancelled document leaves both its entry and its reversal.
create or replace function public.gl_reverse_entry(p_entry_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_entry  public.gl_journal_entries%rowtype;
  v_lines  jsonb;
  v_new_id uuid;
begin
  select * into v_entry from public.gl_journal_entries where id = p_entry_id;
  if v_entry.id is null then
    raise exception 'Journal entry % does not exist', p_entry_id using errcode = '23503';
  end if;
  if v_entry.reversal_of is not null then
    raise exception 'Entry % is itself a reversal', p_entry_id using errcode = '23514';
  end if;
  if v_entry.reversed_by is not null then
    return v_entry.reversed_by;
  end if;

  select jsonb_agg(jsonb_build_object(
           'account', a.code,
           'debit', l.credit,
           'credit', l.debit,
           'memo', l.memo,
           'party_type', l.party_type,
           'party_id', l.party_id
         ) order by l.line_no)
    into v_lines
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
   where l.entry_id = p_entry_id;

  v_new_id := public._gl_post_entry_core(
    v_entry.company_id,
    now(),
    v_entry.source_type,
    v_entry.source_id,
    v_lines,
    coalesce('عكس قيد: ' || coalesce(v_entry.memo, v_entry.entry_no::text), 'عكس قيد'),
    p_entry_id
  );

  update public.gl_journal_entries
     set status = 'reversed', reversed_by = v_new_id
   where id = p_entry_id;

  return v_new_id;
end;
$function$;

-- Reverses the entry a document produced, if it produced one.
create or replace function public.gl_reverse_source(
  p_company_id uuid,
  p_source_type text,
  p_source_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_entry_id uuid;
begin
  select id into v_entry_id
    from public.gl_journal_entries
   where company_id = p_company_id
     and source_type = p_source_type
     and source_id = p_source_id
     and reversal_of is null;
  if v_entry_id is null then
    return null;
  end if;
  return public.gl_reverse_entry(v_entry_id);
end;
$function$;

-- ---------------------------------------------------------------------------
-- 5) Posting rules, one per document
-- ---------------------------------------------------------------------------
-- Every rule returns the lines as jsonb and posts nothing. The entry points in
-- section 6 post them. Keeping the two apart means a rule can be read (and
-- tested) without a document being written.

-- A company with no chart yet posts nothing: the accounting module can be
-- switched on per company by seeding its chart, and no document is blocked
-- while it is off.
create or replace function public.gl_ready(p_company_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $function$
  select exists (
    select 1 from public.gl_accounts where company_id = p_company_id
  );
$function$;

-- Sale
--   debit  drawer/bank for what was collected, per tender
--   debit  العملاء for what is still owed (credit if the customer overpaid)
--   debit  خصم مسموح به for the discount, so revenue stays gross
--   credit إيرادات المبيعات for the subtotal
--   credit ضريبة مستحقة for the tax
--   debit  تكلفة المبيعات / credit المخزون for the cost of what left the shelf
create or replace function public.gl_sale_lines(p_sale public.sales)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_lines     jsonb := '[]'::jsonb;
  v_pay       record;
  v_collected numeric(15,4) := 0;
  v_owed      numeric(15,4);
  v_cogs      numeric(15,4) := 0;
begin
  for v_pay in
    select sp.payment_method, sum(sp.amount) as amount
      from public.sale_payments sp
     where sp.sale_id = p_sale.id
       and sp.amount > 0
     group by sp.payment_method
  loop
    v_collected := v_collected + v_pay.amount;
    v_lines := v_lines || jsonb_build_object(
      'account', public.gl_cash_code_for_method(p_sale.company_id, v_pay.payment_method),
      'debit', v_pay.amount,
      'credit', 0,
      'memo', 'تحصيل بيع'
    );
  end loop;

  -- No payment rows but a paid amount: the invoice says money came in and does
  -- not say where. The drawer is the only account we can honestly choose, and
  -- the memo says so.
  if v_collected = 0 and coalesce(p_sale.paid_amount, 0) > 0 then
    v_collected := p_sale.paid_amount;
    v_lines := v_lines || jsonb_build_object(
      'account', '1101',
      'debit', p_sale.paid_amount,
      'credit', 0,
      'memo', 'محصَّل بدون صف دفع'
    );
  end if;

  v_owed := coalesce(p_sale.total, 0) - v_collected;
  if v_owed > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '1201', 'debit', v_owed, 'credit', 0,
      'party_type', 'customer', 'party_id', p_sale.customer_id
    );
  elsif v_owed < 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '1201', 'debit', 0, 'credit', -v_owed,
      'party_type', 'customer', 'party_id', p_sale.customer_id,
      'memo', 'دفعة زيادة على الفاتورة'
    );
  end if;

  if coalesce(p_sale.discount, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '4102', 'debit', p_sale.discount, 'credit', 0
    );
  end if;
  if coalesce(p_sale.subtotal, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '4101', 'debit', 0, 'credit', p_sale.subtotal
    );
  end if;
  if coalesce(p_sale.tax_amount, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '2101', 'debit', 0, 'credit', p_sale.tax_amount
    );
  end if;

  -- Cost of goods sold comes from the stock movements the sale created, at the
  -- cost recorded on them (the branch weighted average at the time of sale).
  select coalesce(sum(-sm.quantity * coalesce(sm.unit_cost, 0)), 0)
    into v_cogs
    from public.stock_movements sm
   where sm.company_id = p_sale.company_id
     and sm.reference_type = 'sale'
     and sm.reference_id = p_sale.id
     and sm.quantity < 0;

  if v_cogs > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '5101', 'debit', v_cogs, 'credit', 0
    ) || jsonb_build_object(
      'account', '1301', 'debit', 0, 'credit', v_cogs
    );
  end if;

  return v_lines;
end;
$function$;

-- Sale return: the sale entry, mirrored, plus the goods coming back to stock.
create or replace function public.gl_sale_return_lines(p_return public.sale_returns)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_lines   jsonb := '[]'::jsonb;
  v_cost    numeric(15,4) := 0;
  v_cash    numeric(15,4);
  v_credit  numeric(15,4);
begin
  v_cash := coalesce(p_return.cash_refund_amount, 0);
  v_credit := coalesce(p_return.credit_amount, 0);

  if coalesce(p_return.subtotal, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '4101', 'debit', p_return.subtotal, 'credit', 0
    );
  end if;
  if coalesce(p_return.tax_amount, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '2101', 'debit', p_return.tax_amount, 'credit', 0
    );
  end if;
  if coalesce(p_return.discount, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '4102', 'debit', 0, 'credit', p_return.discount
    );
  end if;
  if v_cash > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', public.gl_cash_code_for_method(p_return.company_id, p_return.refund_method),
      'debit', 0, 'credit', v_cash
    );
  end if;
  if v_credit > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '1201', 'debit', 0, 'credit', v_credit,
      'party_type', 'customer', 'party_id', p_return.customer_id
    );
  end if;

  select coalesce(sum(sm.quantity * coalesce(sm.unit_cost, 0)), 0)
    into v_cost
    from public.stock_movements sm
   where sm.company_id = p_return.company_id
     and sm.reference_type = 'sale_return'
     and sm.reference_id = p_return.id
     and sm.quantity > 0;

  if v_cost > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '1301', 'debit', v_cost, 'credit', 0
    ) || jsonb_build_object(
      'account', '5101', 'debit', 0, 'credit', v_cost
    );
  end if;

  return v_lines;
end;
$function$;

-- Purchase: stock in at cost, VAT on purchases as a debit, the supplier for
-- what is not paid yet.
create or replace function public.gl_purchase_lines(p_purchase public.purchases)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_lines   jsonb := '[]'::jsonb;
  v_paid    numeric(15,4) := coalesce(p_purchase.paid_amount, 0);
  v_net     numeric(15,4);
  v_owed    numeric(15,4);
begin
  v_net := coalesce(p_purchase.subtotal, 0) - coalesce(p_purchase.discount, 0);
  if v_net > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '1301', 'debit', v_net, 'credit', 0
    );
  end if;
  if coalesce(p_purchase.tax_amount, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '1401', 'debit', p_purchase.tax_amount, 'credit', 0
    );
  end if;
  if v_paid > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', public.gl_cash_code_for_method(p_purchase.company_id, p_purchase.payment_method),
      'debit', 0, 'credit', v_paid
    );
  end if;

  v_owed := coalesce(p_purchase.total, 0) - v_paid;
  if v_owed > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '2201', 'debit', 0, 'credit', v_owed,
      'party_type', 'supplier', 'party_id', p_purchase.supplier_id
    );
  elsif v_owed < 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '2201', 'debit', -v_owed, 'credit', 0,
      'party_type', 'supplier', 'party_id', p_purchase.supplier_id
    );
  end if;

  return v_lines;
end;
$function$;

create or replace function public.gl_expense_lines(p_expense public.expenses)
returns jsonb
language sql
stable
security definer
set search_path = public
as $function$
  select jsonb_build_array(
    jsonb_build_object('account', '5201', 'debit', p_expense.amount, 'credit', 0,
                       'memo', p_expense.description),
    jsonb_build_object('account',
      public.gl_cash_code_for_method(p_expense.company_id, p_expense.payment_method),
      'debit', 0, 'credit', p_expense.amount)
  );
$function$;

create or replace function public.gl_customer_payment_lines(p_payment public.customer_payments)
returns jsonb
language sql
stable
security definer
set search_path = public
as $function$
  select jsonb_build_array(
    jsonb_build_object('account',
      public.gl_cash_code_for_method(p_payment.company_id, p_payment.method),
      'debit', p_payment.amount, 'credit', 0),
    jsonb_build_object('account', '1201', 'debit', 0, 'credit', p_payment.amount,
                       'party_type', 'customer', 'party_id', p_payment.customer_id)
  );
$function$;

create or replace function public.gl_supplier_payment_lines(p_payment public.supplier_payments)
returns jsonb
language sql
stable
security definer
set search_path = public
as $function$
  select jsonb_build_array(
    jsonb_build_object('account', '2201', 'debit', p_payment.amount, 'credit', 0,
                       'party_type', 'supplier', 'party_id', p_payment.supplier_id),
    jsonb_build_object('account',
      public.gl_cash_code_for_method(p_payment.company_id, p_payment.payment_method),
      'debit', 0, 'credit', p_payment.amount)
  );
$function$;

create or replace function public.gl_salary_lines(p_salary public.employee_salaries)
returns jsonb
language sql
stable
security definer
set search_path = public
as $function$
  select jsonb_build_array(
    jsonb_build_object('account', '5301', 'debit', p_salary.net_amount, 'credit', 0,
                       'party_type', 'employee', 'party_id', p_salary.employee_id),
    jsonb_build_object('account',
      public.gl_cash_code_for_method(p_salary.company_id, p_salary.payment_method),
      'debit', 0, 'credit', p_salary.net_amount)
  );
$function$;

-- ---------------------------------------------------------------------------
-- 6) Entry points: one per document
-- ---------------------------------------------------------------------------

create or replace function public.gl_post_sale(p_sale_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_sale public.sales%rowtype;
begin
  select * into v_sale from public.sales where id = p_sale_id;
  if v_sale.id is null or v_sale.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_sale.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_sale.company_id, v_sale.sale_date, 'sale', v_sale.id,
    public.gl_sale_lines(v_sale),
    'فاتورة بيع ' || coalesce(v_sale.invoice_number, left(v_sale.id::text, 8)),
    null
  );
end;
$function$;

create or replace function public.gl_post_sale_return(p_return_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_return public.sale_returns%rowtype;
begin
  select * into v_return from public.sale_returns where id = p_return_id;
  if v_return.id is null or v_return.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_return.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_return.company_id, v_return.return_date::timestamptz, 'sale_return',
    v_return.id, public.gl_sale_return_lines(v_return),
    'مرتجع بيع ' || coalesce(v_return.return_number, left(v_return.id::text, 8)),
    null
  );
end;
$function$;

create or replace function public.gl_post_purchase(p_purchase_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_purchase public.purchases%rowtype;
begin
  select * into v_purchase from public.purchases where id = p_purchase_id;
  if v_purchase.id is null or v_purchase.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_purchase.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_purchase.company_id, v_purchase.purchase_date::timestamptz, 'purchase',
    v_purchase.id, public.gl_purchase_lines(v_purchase),
    'فاتورة شراء ' || coalesce(v_purchase.invoice_number, left(v_purchase.id::text, 8)),
    null
  );
end;
$function$;

create or replace function public.gl_post_expense(p_expense_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_expense public.expenses%rowtype;
begin
  select * into v_expense from public.expenses where id = p_expense_id;
  if v_expense.id is null or coalesce(v_expense.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_expense.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_expense.company_id, v_expense.expense_date::timestamptz, 'expense',
    v_expense.id, public.gl_expense_lines(v_expense),
    'مصروف: ' || v_expense.description,
    null
  );
end;
$function$;

create or replace function public.gl_post_customer_payment(p_payment_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_payment public.customer_payments%rowtype;
begin
  select * into v_payment from public.customer_payments where id = p_payment_id;
  if v_payment.id is null or coalesce(v_payment.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_payment.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_payment.company_id, v_payment.created_at, 'customer_payment',
    v_payment.id, public.gl_customer_payment_lines(v_payment),
    'دفعة عميل',
    null
  );
end;
$function$;

create or replace function public.gl_post_supplier_payment(p_payment_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_payment public.supplier_payments%rowtype;
begin
  select * into v_payment from public.supplier_payments where id = p_payment_id;
  if v_payment.id is null or coalesce(v_payment.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_payment.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_payment.company_id, v_payment.payment_date::timestamptz,
    'supplier_payment', v_payment.id,
    public.gl_supplier_payment_lines(v_payment),
    'دفعة مورد',
    null
  );
end;
$function$;

create or replace function public.gl_post_salary(p_salary_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_salary public.employee_salaries%rowtype;
begin
  select * into v_salary from public.employee_salaries where id = p_salary_id;
  if v_salary.id is null or v_salary.paid_at is null then
    return null;
  end if;
  if coalesce(v_salary.net_amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_salary.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_salary.company_id, v_salary.paid_at, 'payroll', v_salary.id,
    public.gl_salary_lines(v_salary),
    'راتب شهر ' || to_char(v_salary.salary_month, 'YYYY-MM'),
    null
  );
end;
$function$;

-- Rewrites the entry of a document that is edited in place. Keeps the entry
-- number; replaces its lines and memo. Posts a new entry when there is none.
create or replace function public.gl_replace_source_entry(
  p_company_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_lines jsonb,
  p_memo text,
  p_entry_date timestamptz
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_entry_id uuid;
  v_line     jsonb;
  v_i        int := 0;
  v_d        numeric(15,4);
  v_c        numeric(15,4);
  v_account  public.gl_accounts%rowtype;
begin
  select id into v_entry_id
    from public.gl_journal_entries
   where company_id = p_company_id
     and source_type = p_source_type
     and source_id = p_source_id
     and reversal_of is null
     and reversed_by is null;

  if v_entry_id is null then
    return public._gl_post_entry_core(
      p_company_id, p_entry_date, p_source_type, p_source_id, p_lines, p_memo, null
    );
  end if;

  delete from public.gl_journal_lines where entry_id = v_entry_id;

  for v_line in select * from jsonb_array_elements(p_lines) loop
    v_d := coalesce((v_line ->> 'debit')::numeric, 0);
    v_c := coalesce((v_line ->> 'credit')::numeric, 0);
    if v_d = 0 and v_c = 0 then
      continue;
    end if;
    if v_d < 0 or v_c < 0 or (v_d > 0 and v_c > 0) then
      raise exception 'A journal line moves one side only (%)', v_line
        using errcode = '23514';
    end if;

    select * into v_account
      from public.gl_accounts
     where company_id = p_company_id and code = (v_line ->> 'account');
    if v_account.id is null then
      raise exception 'GL account % does not exist for this company',
        (v_line ->> 'account') using errcode = '23503';
    end if;

    v_i := v_i + 1;
    insert into public.gl_journal_lines
      (entry_id, company_id, line_no, account_id, debit, credit, memo,
       party_type, party_id)
    values (
      v_entry_id, p_company_id, v_i, v_account.id, v_d, v_c,
      v_line ->> 'memo', v_line ->> 'party_type', (v_line ->> 'party_id')::uuid
    );
  end loop;

  update public.gl_journal_entries
     set memo = left(p_memo, 500), entry_date = p_entry_date
   where id = v_entry_id;

  return v_entry_id;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 7) Triggers: the entry lands with the document
-- ---------------------------------------------------------------------------

create or replace function public.gl_trigger_sale()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  if tg_op = 'INSERT' then
    if new.status = 'confirmed' then
      perform public.gl_post_sale(new.id);
    end if;
  elsif tg_op = 'UPDATE' then
    if new.status = 'confirmed' and old.status is distinct from 'confirmed' then
      perform public.gl_post_sale(new.id);
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      perform public.gl_reverse_source(new.company_id, 'sale', new.id);
    end if;
  end if;
  return null;
end;
$function$;

create or replace function public.gl_trigger_sale_return()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  if tg_op = 'INSERT' then
    if new.status = 'confirmed' then
      perform public.gl_post_sale_return(new.id);
    end if;
  elsif tg_op = 'UPDATE' then
    if new.status = 'confirmed' and old.status is distinct from 'confirmed' then
      perform public.gl_post_sale_return(new.id);
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      perform public.gl_reverse_source(new.company_id, 'sale_return', new.id);
    end if;
  end if;
  return null;
end;
$function$;

create or replace function public.gl_trigger_purchase()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  if tg_op = 'INSERT' then
    if new.status = 'confirmed' then
      perform public.gl_post_purchase(new.id);
    end if;
  elsif tg_op = 'UPDATE' then
    if new.status = 'confirmed' and old.status is distinct from 'confirmed' then
      perform public.gl_post_purchase(new.id);
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      perform public.gl_reverse_source(new.company_id, 'purchase', new.id);
    end if;
  end if;
  return null;
end;
$function$;

create or replace function public.gl_trigger_expense()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  -- An expense is the one document that is edited in place, so its entry is
  -- rewritten in place too: same entry number, new amounts. A reversal plus a
  -- new entry would leave two entries against one expense id.
  if tg_op = 'INSERT' then
    perform public.gl_post_expense(new.id);
  elsif tg_op = 'UPDATE' then
    perform public.gl_replace_source_entry(
      new.company_id, 'expense', new.id,
      public.gl_expense_lines(new),
      'مصروف: ' || new.description,
      new.expense_date::timestamptz
    );
  elsif tg_op = 'DELETE' then
    perform public.gl_reverse_source(old.company_id, 'expense', old.id);
  end if;
  return null;
end;
$function$;

create or replace function public.gl_trigger_customer_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  perform public.gl_post_customer_payment(new.id);
  return null;
end;
$function$;

create or replace function public.gl_trigger_supplier_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  perform public.gl_post_supplier_payment(new.id);
  return null;
end;
$function$;

create or replace function public.gl_trigger_salary()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  if tg_op = 'INSERT' then
    if new.paid_at is not null then
      perform public.gl_post_salary(new.id);
    end if;
  elsif tg_op = 'UPDATE' then
    if new.paid_at is not null and old.paid_at is null then
      perform public.gl_post_salary(new.id);
    end if;
  end if;
  return null;
end;
$function$;

drop trigger if exists gl_sales_post on public.sales;
create trigger gl_sales_post
  after insert or update on public.sales
  for each row execute function public.gl_trigger_sale();

drop trigger if exists gl_sale_returns_post on public.sale_returns;
create trigger gl_sale_returns_post
  after insert or update on public.sale_returns
  for each row execute function public.gl_trigger_sale_return();

drop trigger if exists gl_purchases_post on public.purchases;
create trigger gl_purchases_post
  after insert or update on public.purchases
  for each row execute function public.gl_trigger_purchase();

drop trigger if exists gl_expenses_post on public.expenses;
create trigger gl_expenses_post
  after insert or update or delete on public.expenses
  for each row execute function public.gl_trigger_expense();

drop trigger if exists gl_customer_payments_post on public.customer_payments;
create trigger gl_customer_payments_post
  after insert on public.customer_payments
  for each row execute function public.gl_trigger_customer_payment();

drop trigger if exists gl_supplier_payments_post on public.supplier_payments;
create trigger gl_supplier_payments_post
  after insert on public.supplier_payments
  for each row execute function public.gl_trigger_supplier_payment();

drop trigger if exists gl_salaries_post on public.employee_salaries;
create trigger gl_salaries_post
  after insert or update on public.employee_salaries
  for each row execute function public.gl_trigger_salary();

-- ---------------------------------------------------------------------------
-- 7b) Cost of a sale that is written before its stock movements
-- ---------------------------------------------------------------------------

-- Most sales confirm through an update, and the stock movements are written by
-- the BEFORE trigger of that same statement, so the cost is there when the
-- entry is built. An offline sale is different: the row is inserted already
-- confirmed and its movements follow, so the entry would go out with no cost
-- of goods sold. This adds the cost to that entry once its movements exist.
create or replace function public.gl_add_document_cost(
  p_source_type text,
  p_source_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_entry       public.gl_journal_entries%rowtype;
  v_cogs        numeric(15,4) := 0;
  v_line_no     int;
  v_company     uuid;
  v_debit_id    uuid;
  v_credit_id   uuid;
  v_debit_line  uuid;
  v_credit_line uuid;
begin
  select * into v_entry
    from public.gl_journal_entries
   where source_type = p_source_type
     and source_id = p_source_id
     and reversal_of is null
     and status = 'posted';

  if v_entry.id is null then
    return;
  end if;

  v_company := v_entry.company_id;

  if p_source_type = 'sale' then
    select coalesce(sum(-sm.quantity * coalesce(sm.unit_cost, 0)), 0)
      into v_cogs
      from public.stock_movements sm
     where sm.company_id = v_company
       and sm.reference_type = 'sale'
       and sm.reference_id = p_source_id
       and sm.quantity < 0;
  elsif p_source_type = 'sale_return' then
    select coalesce(sum(sm.quantity * coalesce(sm.unit_cost, 0)), 0)
      into v_cogs
      from public.stock_movements sm
     where sm.company_id = v_company
       and sm.reference_type = 'sale_return'
       and sm.reference_id = p_source_id
       and sm.quantity > 0;
  else
    return;
  end if;

  if v_cogs <= 0 then
    return;
  end if;

  if p_source_type = 'sale' then
    select id into v_debit_id from public.gl_accounts
     where company_id = v_company and code = '5101';
    select id into v_credit_id from public.gl_accounts
     where company_id = v_company and code = '1301';
  else
    select id into v_debit_id from public.gl_accounts
     where company_id = v_company and code = '1301';
    select id into v_credit_id from public.gl_accounts
     where company_id = v_company and code = '5101';
  end if;

  if v_debit_id is null or v_credit_id is null then
    return;
  end if;

  select id into v_debit_line
    from public.gl_journal_lines
   where entry_id = v_entry.id and account_id = v_debit_id and debit > 0
   limit 1;
  select id into v_credit_line
    from public.gl_journal_lines
   where entry_id = v_entry.id and account_id = v_credit_id and credit > 0
   limit 1;

  -- A sale with several items writes one movement per item, so this runs more
  -- than once per document: the pair is set to the total, not added to.
  if v_debit_line is not null and v_credit_line is not null then
    update public.gl_journal_lines set debit = v_cogs where id = v_debit_line;
    update public.gl_journal_lines set credit = v_cogs where id = v_credit_line;
    return;
  end if;

  select coalesce(max(line_no), 0) into v_line_no
    from public.gl_journal_lines where entry_id = v_entry.id;

  if v_debit_line is null then
    insert into public.gl_journal_lines
      (entry_id, company_id, line_no, account_id, debit, credit, memo)
    values (v_entry.id, v_company, v_line_no + 1, v_debit_id, v_cogs, 0,
            'تكلفة المستند');
    v_line_no := v_line_no + 1;
  end if;

  if v_credit_line is null then
    insert into public.gl_journal_lines
      (entry_id, company_id, line_no, account_id, debit, credit, memo)
    values (v_entry.id, v_company, v_line_no + 1, v_credit_id, 0, v_cogs,
            'تكلفة المستند');
  end if;
end;
$function$;

create or replace function public.gl_trigger_stock_cost()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  if new.reference_id is not null
     and new.reference_type in ('sale', 'sale_return') then
    perform public.gl_add_document_cost(new.reference_type, new.reference_id);
  end if;
  return null;
end;
$function$;

drop trigger if exists gl_stock_movements_cost on public.stock_movements;
create trigger gl_stock_movements_cost
  after insert on public.stock_movements
  for each row execute function public.gl_trigger_stock_cost();

revoke all on function public.gl_add_document_cost(text, uuid) from public, anon, authenticated;
revoke all on function public.gl_trigger_stock_cost() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 8) The statements
-- ---------------------------------------------------------------------------

-- The first day of the fiscal year that p_date falls in, from the company's
-- own setting (default January).
create or replace function public.gl_fiscal_year_start(
  p_company_id uuid,
  p_date date
)
returns date
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_month int;
  v_year  int;
begin
  select coalesce(fiscal_year_start_month, 1) into v_month
    from public.company_settings where company_id = p_company_id;
  if v_month is null then
    v_month := 1;
  end if;

  v_year := extract(year from p_date)::int;
  if extract(month from p_date)::int < v_month then
    v_year := v_year - 1;
  end if;

  return make_date(v_year, v_month, 1);
end;
$function$;

-- ميزان المراجعة: opening balance before p_from, movement inside the period,
-- closing balance at p_to. Every account of the company is listed, so an
-- account that was never used shows zeros instead of disappearing.
create or replace function public.gl_trial_balance(
  p_company_id uuid,
  p_from date,
  p_to date
)
returns table (
  code text,
  name text,
  kind text,
  normal_side text,
  opening_debit numeric,
  opening_credit numeric,
  period_debit numeric,
  period_credit numeric,
  closing_debit numeric,
  closing_credit numeric
)
language sql
stable
security invoker
set search_path = public
as $function$
  with lines as (
    select l.account_id,
           e.entry_date::date as entry_date,
           l.debit,
           l.credit
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and e.status = 'posted'
  ),
  agg as (
    select a.id,
           a.code,
           a.name,
           a.kind,
           a.normal_side,
           coalesce(sum(case when li.entry_date < p_from
                             then li.debit else 0 end), 0) as od,
           coalesce(sum(case when li.entry_date < p_from
                             then li.credit else 0 end), 0) as oc,
           coalesce(sum(case when li.entry_date >= p_from and li.entry_date <= p_to
                             then li.debit else 0 end), 0) as pd,
           coalesce(sum(case when li.entry_date >= p_from and li.entry_date <= p_to
                             then li.credit else 0 end), 0) as pc
      from public.gl_accounts a
      left join lines li on li.account_id = a.id
     where a.company_id = p_company_id
     group by a.id, a.code, a.name, a.kind, a.normal_side
  )
  select agg.code,
         agg.name,
         agg.kind,
         agg.normal_side,
         (case when agg.od - agg.oc > 0 then agg.od - agg.oc else 0 end),
         (case when agg.oc - agg.od > 0 then agg.oc - agg.od else 0 end),
         agg.pd,
         agg.pc,
         (case when (agg.od - agg.oc) + (agg.pd - agg.pc) > 0
               then (agg.od - agg.oc) + (agg.pd - agg.pc) else 0 end),
         (case when (agg.oc - agg.od) + (agg.pc - agg.pd) > 0
               then (agg.oc - agg.od) + (agg.pc - agg.pd) else 0 end)
    from agg
   order by agg.code;
$function$;

-- الميزانية: what the company owns, what it owes, and what is left for the
-- owners, at p_as_of. Profit that has never been closed into retained
-- earnings is shown on its own line so the sheet still balances.
create or replace function public.gl_balance_sheet(
  p_company_id uuid,
  p_as_of date
)
returns table (
  section text,
  code text,
  name text,
  amount numeric,
  sort_key int
)
language plpgsql
stable
security invoker
set search_path = public
as $function$
declare
  v_fy_start date;
  v_prior    numeric;
  v_current  numeric;
begin
  v_fy_start := public.gl_fiscal_year_start(p_company_id, p_as_of);

  return query
  select case a.kind
           when 'asset' then 'asset'
           when 'liability' then 'liability'
           else 'equity'
         end,
         a.code,
         a.name,
         case when a.kind = 'asset'
              then sum(l.debit - l.credit)
              else sum(l.credit - l.debit)
         end,
         (case a.kind when 'asset' then 1 when 'liability' then 2 else 3 end) * 1000
           + row_number() over (order by a.code)::int
    from public.gl_accounts a
    join public.gl_journal_lines l on l.account_id = a.id
    join public.gl_journal_entries e on e.id = l.entry_id
   where a.company_id = p_company_id
     and a.kind in ('asset', 'liability', 'equity')
     and e.status = 'posted'
     and e.entry_date::date <= p_as_of
   group by a.id, a.kind, a.code, a.name
  having sum(l.debit - l.credit) <> 0;

  select coalesce(sum(l.credit - l.debit), 0) into v_prior
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
     and e.entry_date::date < v_fy_start;

  select coalesce(sum(l.credit - l.debit), 0) into v_current
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
     and e.entry_date::date >= v_fy_start
     and e.entry_date::date <= p_as_of;

  if v_prior <> 0 then
    return query select 'equity'::text, '3299'::text,
      'أرباح سنوات سابقة غير مقفلة'::text, v_prior, 3300;
  end if;
  if v_current <> 0 then
    return query select 'equity'::text, '3298'::text,
      'صافي ربح الفترة'::text, v_current, 3301;
  end if;
  return;
end;
$function$;

-- قائمة الدخل للفترة: إيراد − مصروف، من نفس القيود.
create or replace function public.gl_income_statement(
  p_company_id uuid,
  p_from date,
  p_to date
)
returns table (
  code text,
  name text,
  kind text,
  amount numeric
)
language sql
stable
security invoker
set search_path = public
as $function$
  select a.code,
         a.name,
         a.kind,
         sum(case when a.kind = 'revenue'
                  then l.credit - l.debit
                  else l.debit - l.credit end)
    from public.gl_accounts a
    join public.gl_journal_lines l on l.account_id = a.id
    join public.gl_journal_entries e on e.id = l.entry_id
   where a.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
     and e.entry_date::date >= p_from
     and e.entry_date::date <= p_to
   group by a.id, a.code, a.name, a.kind
  having sum(case when a.kind = 'revenue'
                  then l.credit - l.debit
                  else l.debit - l.credit end) <> 0
   order by a.code;
$function$;

-- ---------------------------------------------------------------------------
-- 9) Chart maintenance and the fiscal year setting
-- ---------------------------------------------------------------------------

create or replace function public.gl_create_account(
  p_company_id uuid,
  p_code text,
  p_name text,
  p_kind text,
  p_normal_side text,
  p_parent_code text default null,
  p_is_postable boolean default true
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_parent uuid;
  v_id     uuid;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  if p_kind not in ('asset', 'liability', 'equity', 'revenue', 'expense') then
    raise exception 'Unknown account kind %', p_kind using errcode = '22023';
  end if;
  if p_normal_side not in ('debit', 'credit') then
    raise exception 'Unknown normal side %', p_normal_side using errcode = '22023';
  end if;
  if btrim(coalesce(p_code, '')) = '' or btrim(coalesce(p_name, '')) = '' then
    raise exception 'An account needs a code and a name' using errcode = '22023';
  end if;

  if p_parent_code is not null then
    select id into v_parent from public.gl_accounts
     where company_id = p_company_id and code = p_parent_code;
    if v_parent is null then
      raise exception 'Parent account % does not exist', p_parent_code
        using errcode = '23503';
    end if;
  end if;

  insert into public.gl_accounts
    (company_id, code, name, kind, normal_side, parent_id, is_postable)
  values
    (p_company_id, btrim(p_code), btrim(p_name), p_kind, p_normal_side,
     v_parent, p_is_postable)
  returning id into v_id;

  return v_id;
end;
$function$;

-- The code is the account's identity in every posting rule, so it cannot be
-- changed here: rename it, move it under another grouping account, or stop
-- using it. A code is only ever set once, at creation.
create or replace function public.gl_update_account(
  p_account_id uuid,
  p_name text,
  p_is_active boolean,
  p_parent_code text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_account public.gl_accounts%rowtype;
  v_parent  uuid;
begin
  select * into v_account from public.gl_accounts where id = p_account_id;
  if v_account.id is null then
    raise exception 'Account % does not exist', p_account_id using errcode = '23503';
  end if;
  if not public.is_company_member(v_account.company_id) then
    raise exception 'Permission denied: not a member of company %',
      v_account.company_id using errcode = '42501';
  end if;

  if p_parent_code is not null then
    select id into v_parent from public.gl_accounts
     where company_id = v_account.company_id and code = p_parent_code;
    if v_parent is null then
      raise exception 'Parent account % does not exist', p_parent_code
        using errcode = '23503';
    end if;
    if v_parent = p_account_id then
      raise exception 'An account cannot be its own parent' using errcode = '23514';
    end if;
  end if;

  update public.gl_accounts
     set name = coalesce(nullif(btrim(p_name), ''), name),
         is_active = coalesce(p_is_active, is_active),
         parent_id = case when p_parent_code is null then parent_id else v_parent end,
         updated_at = now()
   where id = p_account_id;
end;
$function$;

create or replace function public.gl_set_fiscal_year(
  p_company_id uuid,
  p_month int
)
returns void
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  if p_month is null or p_month < 1 or p_month > 12 then
    raise exception 'The fiscal year starts in a month between 1 and 12'
      using errcode = '22023';
  end if;
  insert into public.company_settings (company_id, fiscal_year_start_month)
  values (p_company_id, p_month)
  on conflict (company_id)
  do update set fiscal_year_start_month = excluded.fiscal_year_start_month;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 10) Seeding: the chart every company gets
-- ---------------------------------------------------------------------------

-- The whole seed in one place, without a membership check, so it can also run
-- from the company trigger. gl_seed_default_chart (client facing) keeps its
-- check and delegates here.
create or replace function public._gl_seed_chart_core(p_company_id uuid)
returns int
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_inserted int := 0;
  v_extra    int := 0;
begin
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

  v_extra := public.gl_seed_extra_accounts(p_company_id);
  perform public.gl_link_cash_accounts(p_company_id);

  return v_inserted + v_extra;
end;
$function$;

create or replace function public.gl_seed_default_chart(p_company_id uuid)
returns int
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  return public._gl_seed_chart_core(p_company_id);
end;
$function$;

-- Every company gets its chart when it is created. Named zz_ so it runs after
-- the trigger that creates the company's drawers and settings.
create or replace function public.zz_gl_seed_chart_on_company()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  perform public._gl_seed_chart_core(new.id);
  return null;
end;
$function$;

drop trigger if exists zz_gl_companies_seed_chart on public.companies;
create trigger zz_gl_companies_seed_chart
  after insert on public.companies
  for each row execute function public.zz_gl_seed_chart_on_company();

-- Companies that already exist get the chart too. Additive and idempotent:
-- an account that exists is left alone.
do $$
declare
  v_company uuid;
  v_total int := 0;
begin
  for v_company in select id from public.companies loop
    v_total := v_total + public._gl_seed_chart_core(v_company);
  end loop;
  raise notice 'gl chart: % account rows added for existing companies', v_total;
end $$;

-- ---------------------------------------------------------------------------
-- 11) Backfill: the documents that already exist
-- ---------------------------------------------------------------------------
-- Nothing calls this automatically. Run it per company, once, after the chart
-- is in place. Idempotent: a document that already has an entry is skipped by
-- the poster, so running it twice posts nothing new.
create or replace function public.gl_backfill_company(
  p_company_id uuid,
  p_from timestamptz default null
)
returns table (document text, posted int)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_id uuid;
  v_n  int;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  if not public.gl_ready(p_company_id) then
    raise exception 'Company % has no chart of accounts', p_company_id
      using errcode = '22023';
  end if;

  v_n := 0;
  for v_id in
    select s.id from public.sales s
     where s.company_id = p_company_id and s.status = 'confirmed'
       and (p_from is null or s.sale_date >= p_from)
     order by s.sale_date
  loop
    if public.gl_post_sale(v_id) is not null then v_n := v_n + 1; end if;
  end loop;
  document := 'sales'; posted := v_n; return next;

  v_n := 0;
  for v_id in
    select r.id from public.sale_returns r
     where r.company_id = p_company_id and r.status = 'confirmed'
       and (p_from is null or r.return_date >= p_from::date)
     order by r.return_date
  loop
    if public.gl_post_sale_return(v_id) is not null then v_n := v_n + 1; end if;
  end loop;
  document := 'sale_returns'; posted := v_n; return next;

  v_n := 0;
  for v_id in
    select p.id from public.purchases p
     where p.company_id = p_company_id and p.status = 'confirmed'
       and (p_from is null or p.purchase_date >= p_from::date)
     order by p.purchase_date
  loop
    if public.gl_post_purchase(v_id) is not null then v_n := v_n + 1; end if;
  end loop;
  document := 'purchases'; posted := v_n; return next;

  v_n := 0;
  for v_id in
    select x.id from public.expenses x
     where x.company_id = p_company_id
       and (p_from is null or x.expense_date >= p_from::date)
     order by x.expense_date
  loop
    if public.gl_post_expense(v_id) is not null then v_n := v_n + 1; end if;
  end loop;
  document := 'expenses'; posted := v_n; return next;

  v_n := 0;
  for v_id in
    select c.id from public.customer_payments c
     where c.company_id = p_company_id
       and (p_from is null or c.created_at >= p_from)
     order by c.created_at
  loop
    if public.gl_post_customer_payment(v_id) is not null then v_n := v_n + 1; end if;
  end loop;
  document := 'customer_payments'; posted := v_n; return next;

  v_n := 0;
  for v_id in
    select sp.id from public.supplier_payments sp
     where sp.company_id = p_company_id
       and (p_from is null or sp.payment_date >= p_from::date)
     order by sp.payment_date
  loop
    if public.gl_post_supplier_payment(v_id) is not null then v_n := v_n + 1; end if;
  end loop;
  document := 'supplier_payments'; posted := v_n; return next;

  v_n := 0;
  for v_id in
    select es.id from public.employee_salaries es
     where es.company_id = p_company_id and es.paid_at is not null
       and (p_from is null or es.paid_at >= p_from)
     order by es.paid_at
  loop
    if public.gl_post_salary(v_id) is not null then v_n := v_n + 1; end if;
  end loop;
  document := 'payroll'; posted := v_n; return next;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 12) Access
-- ---------------------------------------------------------------------------

revoke all on function public.gl_seed_extra_accounts(uuid) from public, anon, authenticated;
revoke all on function public.gl_link_cash_accounts(uuid) from public, anon, authenticated;
revoke all on function public.gl_cash_code_for_method(uuid, text) from public, anon, authenticated;
revoke all on function public.gl_ready(uuid) from public, anon, authenticated;
revoke all on function public._gl_post_entry_core(uuid, timestamptz, text, uuid, jsonb, text, uuid) from public, anon, authenticated;
revoke all on function public._gl_seed_chart_core(uuid) from public, anon, authenticated;
revoke all on function public.gl_sale_lines(public.sales) from public, anon, authenticated;
revoke all on function public.gl_sale_return_lines(public.sale_returns) from public, anon, authenticated;
revoke all on function public.gl_purchase_lines(public.purchases) from public, anon, authenticated;
revoke all on function public.gl_expense_lines(public.expenses) from public, anon, authenticated;
revoke all on function public.gl_customer_payment_lines(public.customer_payments) from public, anon, authenticated;
revoke all on function public.gl_supplier_payment_lines(public.supplier_payments) from public, anon, authenticated;
revoke all on function public.gl_salary_lines(public.employee_salaries) from public, anon, authenticated;
revoke all on function public.gl_post_sale(uuid) from public, anon, authenticated;
revoke all on function public.gl_post_sale_return(uuid) from public, anon, authenticated;
revoke all on function public.gl_post_purchase(uuid) from public, anon, authenticated;
revoke all on function public.gl_post_expense(uuid) from public, anon, authenticated;
revoke all on function public.gl_post_customer_payment(uuid) from public, anon, authenticated;
revoke all on function public.gl_post_supplier_payment(uuid) from public, anon, authenticated;
revoke all on function public.gl_post_salary(uuid) from public, anon, authenticated;
revoke all on function public.gl_replace_source_entry(uuid, text, uuid, jsonb, text, timestamptz) from public, anon, authenticated;
revoke all on function public.gl_fiscal_year_start(uuid, date) from public, anon, authenticated;
revoke all on function public.zz_gl_seed_chart_on_company() from public, anon, authenticated;

revoke all on function public.gl_post_manual_entry(uuid, timestamptz, text, jsonb, uuid) from public, anon;
revoke all on function public.gl_reverse_entry(uuid) from public, anon;
revoke all on function public.gl_reverse_source(uuid, text, uuid) from public, anon, authenticated;
revoke all on function public.gl_create_account(uuid, text, text, text, text, text, boolean) from public, anon;
revoke all on function public.gl_update_account(uuid, text, boolean, text) from public, anon;
revoke all on function public.gl_set_fiscal_year(uuid, int) from public, anon;
revoke all on function public.gl_trial_balance(uuid, date, date) from public, anon;
revoke all on function public.gl_balance_sheet(uuid, date) from public, anon;
revoke all on function public.gl_income_statement(uuid, date, date) from public, anon;
revoke all on function public.gl_backfill_company(uuid, timestamptz) from public, anon;

grant execute on function public.gl_post_manual_entry(uuid, timestamptz, text, jsonb, uuid) to authenticated;
grant execute on function public.gl_reverse_entry(uuid) to authenticated;
grant execute on function public.gl_create_account(uuid, text, text, text, text, text, boolean) to authenticated;
grant execute on function public.gl_update_account(uuid, text, boolean, text) to authenticated;
grant execute on function public.gl_set_fiscal_year(uuid, int) to authenticated;
grant execute on function public.gl_trial_balance(uuid, date, date) to authenticated;
grant execute on function public.gl_balance_sheet(uuid, date) to authenticated;
grant execute on function public.gl_income_statement(uuid, date, date) to authenticated;
grant execute on function public.gl_backfill_company(uuid, timestamptz) to authenticated;
-- gl_balance_sheet runs as the caller (RLS decides what it may see), so the
-- caller also needs the fiscal-year helper it calls.
grant execute on function public.gl_fiscal_year_start(uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- 13) Checks
-- ---------------------------------------------------------------------------

do $$
declare
  v_missing text[] := array[]::text[];
  v_n int;
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'company_settings'
       and column_name = 'fiscal_year_start_month'
  ) then
    v_missing := v_missing || 'company_settings.fiscal_year_start_month';
  end if;

  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'gl_journal_lines'
       and column_name = 'party_id'
  ) then
    v_missing := v_missing || 'gl_journal_lines.party_id';
  end if;

  select count(*) into v_n
    from pg_trigger
   where not tgisinternal
     and tgname in ('gl_sales_post', 'gl_sale_returns_post', 'gl_purchases_post',
                    'gl_expenses_post', 'gl_customer_payments_post',
                    'gl_supplier_payments_post', 'gl_salaries_post',
                    'gl_stock_movements_cost', 'zz_gl_companies_seed_chart');
  if v_n <> 9 then
    v_missing := v_missing || ('triggers (' || v_n || ' of 9)');
  end if;

  select count(*) into v_n
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('gl_trial_balance', 'gl_balance_sheet', 'gl_income_statement',
                       'gl_post_manual_entry', 'gl_backfill_company',
                       'gl_create_account', 'gl_update_account', 'gl_set_fiscal_year');
  if v_n <> 8 then
    v_missing := v_missing || ('report functions (' || v_n || ' of 8)');
  end if;

  select count(*) into v_n
    from information_schema.role_routine_grants
   where routine_schema = 'public'
     and grantee = 'anon'
     and routine_name like 'gl\_%';
  if v_n <> 0 then
    v_missing := v_missing || ('anon grants on gl functions (' || v_n || ')');
  end if;

  if array_length(v_missing, 1) > 0 then
    raise exception 'gl posting checks failed: %', array_to_string(v_missing, ', ');
  end if;

  raise notice 'gl posting and reports checks passed';
end $$;

commit;
