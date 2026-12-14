-- ============================================================================
-- Migration : 202612140073_gl_party_and_posting_errors.sql
-- Purpose   : A document must never fail because of its journal entry.
--
-- Found on production: INV-2026-0050 has no customer and 0.25 still unpaid.
-- gl_sale_lines wrote party_type = 'customer' with party_id = null, which the
-- check constraint gl_journal_lines_party_check refuses, so confirming that
-- invoice failed at the trigger.
--
-- Two things are fixed here:
--   1. A line only carries a party when it has a party id. A cash invoice with
--      no customer still posts; the receivable line simply has no party on it.
--   2. A posting failure no longer blocks the document. The trigger records it
--      in gl_posting_errors and lets the sale/purchase/expense through, so a
--      cashier can always sell. verify_gl_posting.sql surfaces anything that
--      landed there. A manual entry made by a person stays strict: the person
--      sees the error and fixes the entry.
--
-- Safe to run more than once.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) A party only when there is one
-- ---------------------------------------------------------------------------

create or replace function public.gl_party(p_type text, p_id uuid)
returns jsonb
language sql
immutable
as $function$
  select case
           when p_id is null then '{}'::jsonb
           else jsonb_build_object('party_type', p_type, 'party_id', p_id)
         end;
$function$;

-- ---------------------------------------------------------------------------
-- 2) Posting errors, so a failure is visible instead of fatal
-- ---------------------------------------------------------------------------

create table if not exists public.gl_posting_errors (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  source_type text not null,
  source_id uuid,
  message text not null,
  created_at timestamptz not null default now()
);

create index if not exists gl_posting_errors_company_idx
  on public.gl_posting_errors (company_id, created_at desc);

alter table public.gl_posting_errors enable row level security;

drop policy if exists gl_posting_errors_read on public.gl_posting_errors;
create policy gl_posting_errors_read on public.gl_posting_errors
  for select to authenticated
  using (public.is_company_member(company_id));

revoke all on table public.gl_posting_errors from public, anon, authenticated;
grant select on table public.gl_posting_errors to authenticated;

-- Records one failure without raising.
create or replace function public.gl_record_error(
  p_company_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_message text
)
returns void
language sql
security definer
set search_path = public
as $function$
  insert into public.gl_posting_errors
    (company_id, source_type, source_id, message)
  values (p_company_id, p_source_type, p_source_id, left(coalesce(p_message, '?'), 800));
$function$;

revoke all on function public.gl_record_error(uuid, text, uuid, text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3) The posting rules, with the party added only when it exists
-- ---------------------------------------------------------------------------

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
    v_lines := v_lines || (jsonb_build_object(
      'account', '1201', 'debit', v_owed, 'credit', 0
    ) || public.gl_party('customer', p_sale.customer_id));
  elsif v_owed < 0 then
    v_lines := v_lines || (jsonb_build_object(
      'account', '1201', 'debit', 0, 'credit', -v_owed,
      'memo', 'دفعة زيادة على الفاتورة'
    ) || public.gl_party('customer', p_sale.customer_id));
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

create or replace function public.gl_sale_return_lines(p_return public.sale_returns)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_lines  jsonb := '[]'::jsonb;
  v_cost   numeric(15,4) := 0;
  v_cash   numeric(15,4);
  v_credit numeric(15,4);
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
    v_lines := v_lines || (jsonb_build_object(
      'account', '1201', 'debit', 0, 'credit', v_credit
    ) || public.gl_party('customer', p_return.customer_id));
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

create or replace function public.gl_purchase_lines(p_purchase public.purchases)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_lines jsonb := '[]'::jsonb;
  v_paid  numeric(15,4) := coalesce(p_purchase.paid_amount, 0);
  v_net   numeric(15,4);
  v_owed  numeric(15,4);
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
    v_lines := v_lines || (jsonb_build_object(
      'account', '2201', 'debit', 0, 'credit', v_owed
    ) || public.gl_party('supplier', p_purchase.supplier_id));
  elsif v_owed < 0 then
    v_lines := v_lines || (jsonb_build_object(
      'account', '2201', 'debit', -v_owed, 'credit', 0
    ) || public.gl_party('supplier', p_purchase.supplier_id));
  end if;

  return v_lines;
end;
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
    jsonb_build_object('account', '1201', 'debit', 0, 'credit', p_payment.amount)
      || public.gl_party('customer', p_payment.customer_id)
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
    jsonb_build_object('account', '2201', 'debit', p_payment.amount, 'credit', 0)
      || public.gl_party('supplier', p_payment.supplier_id),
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
    jsonb_build_object('account', '5301', 'debit', p_salary.net_amount, 'credit', 0)
      || public.gl_party('employee', p_salary.employee_id),
    jsonb_build_object('account',
      public.gl_cash_code_for_method(p_salary.company_id, p_salary.payment_method),
      'debit', 0, 'credit', p_salary.net_amount)
  );
$function$;

-- ---------------------------------------------------------------------------
-- 4) The constraint can no longer fire on a party without an id
-- ---------------------------------------------------------------------------

-- Belt and braces for every writer, including a hand-written entry: a party
-- type without a party id is dropped rather than refused.
create or replace function public.gl_fix_line_party()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  if new.party_id is null then
    new.party_type := null;
  end if;
  if new.party_type is null then
    new.party_id := null;
  end if;
  if new.party_type is not null
     and new.party_type not in ('customer', 'supplier', 'employee') then
    new.party_type := null;
    new.party_id := null;
  end if;
  return new;
end;
$function$;

drop trigger if exists gl_journal_lines_fix_party on public.gl_journal_lines;
create trigger gl_journal_lines_fix_party
  before insert or update on public.gl_journal_lines
  for each row execute function public.gl_fix_line_party();

-- ---------------------------------------------------------------------------
-- 5) A posting failure no longer blocks the document
-- ---------------------------------------------------------------------------
-- The document goes through and the reason lands in gl_posting_errors. The
-- entry can be posted again later with gl_post_sale / gl_post_purchase / ...
-- once the cause is fixed, because the writer is idempotent on the document.

create or replace function public.gl_trigger_sale()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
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
  exception when others then
    perform public.gl_record_error(new.company_id, 'sale', new.id, sqlerrm);
  end;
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
  exception when others then
    perform public.gl_record_error(new.company_id, 'sale_return', new.id, sqlerrm);
  end;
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
  exception when others then
    perform public.gl_record_error(new.company_id, 'purchase', new.id, sqlerrm);
  end;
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
  begin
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
  exception when others then
    perform public.gl_record_error(
      coalesce(new.company_id, old.company_id), 'expense',
      coalesce(new.id, old.id), sqlerrm);
  end;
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
  begin
    perform public.gl_post_customer_payment(new.id);
  exception when others then
    perform public.gl_record_error(new.company_id, 'customer_payment', new.id, sqlerrm);
  end;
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
  begin
    perform public.gl_post_supplier_payment(new.id);
  exception when others then
    perform public.gl_record_error(new.company_id, 'supplier_payment', new.id, sqlerrm);
  end;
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
  exception when others then
    perform public.gl_record_error(new.company_id, 'payroll', new.id, sqlerrm);
  end;
  return null;
end;
$function$;

create or replace function public.gl_trigger_stock_cost()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  begin
    if new.reference_id is not null
       and new.reference_type in ('sale', 'sale_return') then
      perform public.gl_add_document_cost(new.reference_type, new.reference_id);
    end if;
  exception when others then
    perform public.gl_record_error(new.company_id, new.reference_type,
                                   new.reference_id, sqlerrm);
  end;
  return null;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 6) The backfill keeps going past a document that cannot post
-- ---------------------------------------------------------------------------

drop function if exists public.gl_backfill_company(uuid, timestamptz);

create or replace function public.gl_backfill_company(
  p_company_id uuid,
  p_from timestamptz default null
)
returns table (document text, posted int, failed int)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_id     uuid;
  v_ok     int;
  v_bad    int;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  if not public.gl_ready(p_company_id) then
    raise exception 'Company % has no chart of accounts', p_company_id
      using errcode = '22023';
  end if;

  v_ok := 0; v_bad := 0;
  for v_id in
    select s.id from public.sales s
     where s.company_id = p_company_id and s.status = 'confirmed'
       and (p_from is null or s.sale_date >= p_from)
     order by s.sale_date
  loop
    begin
      if public.gl_post_sale(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'sale', v_id, sqlerrm);
    end;
  end loop;
  document := 'sales'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select r.id from public.sale_returns r
     where r.company_id = p_company_id and r.status = 'confirmed'
       and (p_from is null or r.return_date >= p_from::date)
     order by r.return_date
  loop
    begin
      if public.gl_post_sale_return(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'sale_return', v_id, sqlerrm);
    end;
  end loop;
  document := 'sale_returns'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select p.id from public.purchases p
     where p.company_id = p_company_id and p.status = 'confirmed'
       and (p_from is null or p.purchase_date >= p_from::date)
     order by p.purchase_date
  loop
    begin
      if public.gl_post_purchase(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'purchase', v_id, sqlerrm);
    end;
  end loop;
  document := 'purchases'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select x.id from public.expenses x
     where x.company_id = p_company_id
       and (p_from is null or x.expense_date >= p_from::date)
     order by x.expense_date
  loop
    begin
      if public.gl_post_expense(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'expense', v_id, sqlerrm);
    end;
  end loop;
  document := 'expenses'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select c.id from public.customer_payments c
     where c.company_id = p_company_id
       and (p_from is null or c.created_at >= p_from)
     order by c.created_at
  loop
    begin
      if public.gl_post_customer_payment(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'customer_payment', v_id, sqlerrm);
    end;
  end loop;
  document := 'customer_payments'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select sp.id from public.supplier_payments sp
     where sp.company_id = p_company_id
       and (p_from is null or sp.payment_date >= p_from::date)
     order by sp.payment_date
  loop
    begin
      if public.gl_post_supplier_payment(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'supplier_payment', v_id, sqlerrm);
    end;
  end loop;
  document := 'supplier_payments'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select es.id from public.employee_salaries es
     where es.company_id = p_company_id and es.paid_at is not null
       and (p_from is null or es.paid_at >= p_from)
     order by es.paid_at
  loop
    begin
      if public.gl_post_salary(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'payroll', v_id, sqlerrm);
    end;
  end loop;
  document := 'payroll'; posted := v_ok; failed := v_bad; return next;
end;
$function$;

revoke all on function public.gl_backfill_company(uuid, timestamptz) from public, anon;
grant execute on function public.gl_backfill_company(uuid, timestamptz) to authenticated;
revoke all on function public.gl_fix_line_party() from public, anon, authenticated;
revoke all on function public.gl_party(text, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 7) Checks
-- ---------------------------------------------------------------------------

do $$
declare
  v_n int;
begin
  select count(*) into v_n from pg_trigger
   where not tgisinternal and tgname = 'gl_journal_lines_fix_party';
  if v_n <> 1 then
    raise exception 'gl_journal_lines_fix_party trigger missing';
  end if;

  select count(*) into v_n from information_schema.tables
   where table_schema = 'public' and table_name = 'gl_posting_errors';
  if v_n <> 1 then
    raise exception 'gl_posting_errors table missing';
  end if;

  raise notice 'gl party and posting-error checks passed';
end $$;

commit;
