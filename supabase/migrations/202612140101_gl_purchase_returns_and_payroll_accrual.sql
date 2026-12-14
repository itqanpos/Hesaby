-- ============================================================================
-- Migration : 202612140101_gl_purchase_returns_and_payroll_accrual.sql
-- Purpose   : Two gaps in the first slice, both visible in the income
--             statement: purchase returns were not posted at all, and a salary
--             was only expensed on the day it was paid.
--
-- 1) Purchase return (مرتجع لمورد)
--    The app already has purchase_returns with its items, the stock movement
--    and the cash refund. Nothing reached the journal, so inventory stayed
--    overstated and the supplier's payable did not move.
--      debit  الموردون            total
--      credit المخزون             total
--      and, when the refund came back in cash or by card:
--      debit  الخزنة/البنك        total
--      credit الموردون            total
--    The purchase return carries no tax column, so the whole total moves
--    through inventory; that is the app's own model.
--
-- 2) Accrued salaries (رواتب مستحقة)
--    A salary row is the month's expense whether or not it has been paid.
--      on the salary row:        debit  الرواتب والأجور / credit رواتب مستحقة
--      when it is paid:          debit  رواتب مستحقة / credit الخزنة
--    A salary that was already expensed by the old rule (paid in the same
--    breath) is left alone: its entry is reused, so nothing is counted twice.
--
-- Safe to run more than once.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) One more source type for a salary payment
-- ---------------------------------------------------------------------------

-- الدروب والأد بيتعملوا على طول: لو الـconstraint موجود بتعريف قديم من غير
-- payroll_payment، الشرط «موجود بالاسم» كان بيعدّي ويكمّل بفحص وهمي.
alter table public.gl_journal_entries
  drop constraint if exists gl_journal_entries_source_type_check;

alter table public.gl_journal_entries
  add constraint gl_journal_entries_source_type_check
  check (source_type in (
    'sale', 'sale_return', 'purchase', 'purchase_return',
    'customer_payment', 'supplier_payment', 'expense', 'payroll',
    'payroll_payment', 'stock_adjustment', 'opening', 'manual'
  ));

-- ---------------------------------------------------------------------------
-- 2) Purchase return
-- ---------------------------------------------------------------------------

create or replace function public.gl_purchase_return_lines(p_return public.purchase_returns)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_lines  jsonb := '[]'::jsonb;
  v_total  numeric(15,4) := coalesce(p_return.total, 0);
  v_cash   boolean;
begin
  if v_total <= 0 then
    return v_lines;
  end if;

  v_cash := p_return.refund_method in ('cash', 'card');

  v_lines := v_lines || (jsonb_build_object(
    'account', '2201', 'debit', v_total, 'credit', 0
  ) || public.gl_party('supplier', p_return.supplier_id));

  v_lines := v_lines || jsonb_build_object(
    'account', '1301', 'debit', 0, 'credit', v_total
  );

  if v_cash then
    v_lines := v_lines || jsonb_build_object(
      'account', public.gl_cash_code_for_method(p_return.company_id, p_return.refund_method),
      'debit', v_total, 'credit', 0
    ) || jsonb_build_object(
      'account', '2201', 'debit', 0, 'credit', v_total
    );
  end if;

  return v_lines;
end;
$function$;

create or replace function public.gl_post_purchase_return(p_return_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_return public.purchase_returns%rowtype;
begin
  select * into v_return from public.purchase_returns where id = p_return_id;
  if v_return.id is null or v_return.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_return.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_return.company_id,
    (v_return.return_date::timestamp + interval '12 hours') at time zone 'UTC',
    'purchase_return',
    v_return.id, public.gl_purchase_return_lines(v_return),
    'مرتجع شراء ' || coalesce(v_return.return_number, left(v_return.id::text, 8)),
    null
  );
end;
$function$;

create or replace function public.gl_trigger_purchase_return()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  begin
    if tg_op = 'INSERT' then
      if new.status = 'confirmed' then
        perform public.gl_post_purchase_return(new.id);
      end if;
    elsif tg_op = 'UPDATE' then
      if new.status = 'confirmed' and old.status is distinct from 'confirmed' then
        perform public.gl_post_purchase_return(new.id);
      elsif old.status = 'confirmed' and new.status = 'cancelled' then
        perform public.gl_reverse_source(new.company_id, 'purchase_return', new.id);
      end if;
    end if;
  exception when others then
    perform public.gl_record_error(new.company_id, 'purchase_return', new.id, sqlerrm);
  end;
  return null;
end;
$function$;

drop trigger if exists gl_purchase_returns_post on public.purchase_returns;
create trigger gl_purchase_returns_post
  after insert or update on public.purchase_returns
  for each row execute function public.gl_trigger_purchase_return();

-- ---------------------------------------------------------------------------
-- 3) Salaries: accrue the month, then settle it
-- ---------------------------------------------------------------------------

create or replace function public.gl_payroll_accrual_lines(p_salary public.employee_salaries)
returns jsonb
language sql
stable
security definer
set search_path = public
as $function$
  select jsonb_build_array(
    jsonb_build_object('account', '5301', 'debit', p_salary.net_amount, 'credit', 0)
      || public.gl_party('employee', p_salary.employee_id),
    jsonb_build_object('account', '2301', 'debit', 0, 'credit', p_salary.net_amount)
      || public.gl_party('employee', p_salary.employee_id)
  );
$function$;

create or replace function public.gl_post_payroll_accrual(p_salary_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_salary public.employee_salaries%rowtype;
begin
  select * into v_salary from public.employee_salaries where id = p_salary_id;
  if v_salary.id is null or coalesce(v_salary.net_amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_salary.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_salary.company_id,
    (date_trunc('month', v_salary.salary_month)::date + interval '12 hours')
      at time zone 'UTC',
    'payroll', v_salary.id,
    public.gl_payroll_accrual_lines(v_salary),
    'راتب شهر ' || to_char(v_salary.salary_month, 'YYYY-MM'),
    null
  );
end;
$function$;

-- True when the salary's entry is a real accrual (it credits رواتب مستحقة).
-- A salary expensed by the old rule has no such line and is not paid again.
create or replace function public.gl_salary_has_accrual(p_salary_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $function$
  select exists (
    select 1
      from public.gl_journal_entries e
      join public.gl_journal_lines l on l.entry_id = e.id
      join public.gl_accounts a on a.id = l.account_id
     where e.source_type = 'payroll'
       and e.source_id = p_salary_id
       and e.reversal_of is null
       and a.code = '2301'
       and l.credit > 0
  );
$function$;

-- The settlement: the payable goes down, the money leaves the drawer.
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
  -- Salaries expensed by the old rule (no رواتب مستحقة line) were already
  -- paid in their own entry; settling them again would take the money twice.
  if not public.gl_salary_has_accrual(v_salary.id) then
    return null;
  end if;

  return public._gl_post_entry_core(
    v_salary.company_id, v_salary.paid_at, 'payroll_payment', v_salary.id,
    jsonb_build_array(
      jsonb_build_object('account', '2301', 'debit', v_salary.net_amount, 'credit', 0)
        || public.gl_party('employee', v_salary.employee_id),
      jsonb_build_object('account',
        public.gl_cash_code_for_method(v_salary.company_id, v_salary.payment_method),
        'debit', 0, 'credit', v_salary.net_amount)
    ),
    'صرف راتب ' || to_char(v_salary.salary_month, 'YYYY-MM'),
    null
  );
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
      perform public.gl_post_payroll_accrual(new.id);
      if new.paid_at is not null then
        perform public.gl_post_salary(new.id);
      end if;
    elsif tg_op = 'UPDATE' then
      if new.paid_at is not null and old.paid_at is null then
        perform public.gl_post_payroll_accrual(new.id);
        perform public.gl_post_salary(new.id);
      end if;
    end if;
  exception when others then
    perform public.gl_record_error(new.company_id, 'payroll', new.id, sqlerrm);
  end;
  return null;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 4) Backfill covers purchase returns and the accrual
-- ---------------------------------------------------------------------------

create or replace function public._gl_backfill_payroll(p_company_id uuid, p_from timestamptz)
returns table (posted int, failed int)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_id  uuid;
  v_ok  int := 0;
  v_bad int := 0;
begin
  for v_id in
    select es.id from public.employee_salaries es
     where es.company_id = p_company_id
       and (p_from is null or es.salary_month >= p_from::date)
     order by es.salary_month
  loop
    begin
      if public.gl_post_payroll_accrual(v_id) is not null then v_ok := v_ok + 1; end if;
      if public.gl_post_salary(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'payroll', v_id, sqlerrm);
    end;
  end loop;
  posted := v_ok; failed := v_bad; return next;
end;
$function$;

create or replace function public.gl_backfill_purchase_returns(
  p_company_id uuid,
  p_from timestamptz default null
)
returns table (posted int, failed int)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_id  uuid;
  v_ok  int := 0;
  v_bad int := 0;
begin
  for v_id in
    select r.id from public.purchase_returns r
     where r.company_id = p_company_id and r.status = 'confirmed'
       and (p_from is null or r.return_date >= p_from::date)
     order by r.return_date
  loop
    begin
      if public.gl_post_purchase_return(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'purchase_return', v_id, sqlerrm);
    end;
  end loop;
  posted := v_ok; failed := v_bad; return next;
end;
$function$;

revoke all on function public.gl_purchase_return_lines(public.purchase_returns)
  from public, anon, authenticated;
revoke all on function public.gl_post_purchase_return(uuid) from public, anon, authenticated;
revoke all on function public.gl_trigger_purchase_return() from public, anon, authenticated;
revoke all on function public.gl_payroll_accrual_lines(public.employee_salaries)
  from public, anon, authenticated;
revoke all on function public.gl_post_payroll_accrual(uuid) from public, anon, authenticated;
revoke all on function public.gl_salary_has_accrual(uuid) from public, anon, authenticated;
revoke all on function public.gl_post_salary(uuid) from public, anon, authenticated;
revoke all on function public.gl_trigger_salary() from public, anon, authenticated;
revoke all on function public._gl_backfill_payroll(uuid, timestamptz)
  from public, anon, authenticated;
revoke all on function public.gl_backfill_purchase_returns(uuid, timestamptz)
  from public, anon, authenticated;

do $$
declare
  v_n   int;
  v_def text;
begin
  select count(*) into v_n from pg_trigger
   where not tgisinternal and tgname = 'gl_purchase_returns_post';
  if v_n <> 1 then
    raise exception 'gl_purchase_returns_post trigger missing';
  end if;

  -- الاسم لوحده مش كفاية: لازم تعريف الـconstraint نفسه يكون فيه
  -- payroll_payment، وإلا يبقى الفحص عدّى على تعريف قديم.
  select count(*) into v_n from pg_constraint
   where conname = 'gl_journal_entries_source_type_check'
     and conrelid = 'public.gl_journal_entries'::regclass;
  if v_n <> 1 then
    raise exception 'source type check missing';
  end if;

  select pg_get_constraintdef(oid) into v_def
    from pg_constraint
   where conname = 'gl_journal_entries_source_type_check'
     and conrelid = 'public.gl_journal_entries'::regclass;
  if v_def is null or position('payroll_payment' in v_def) = 0 then
    raise exception 'source type check does not allow payroll_payment: %', v_def;
  end if;

  -- تأمين زيادة: مفيش أي CHECK تاني على الجدول بيتكلم عن source_type
  -- ومن غير payroll_payment — يعني مفيش تعريف قديم شغّال جنب الجديد.
  select count(*) into v_n
    from pg_constraint
   where conrelid = 'public.gl_journal_entries'::regclass
     and contype = 'c'
     and pg_get_constraintdef(oid) ilike '%source_type%'
     and position('payroll_payment' in pg_get_constraintdef(oid)) = 0;
  if v_n <> 0 then
    raise exception 'a source_type constraint without payroll_payment is still active (%)', v_n;
  end if;

  raise notice 'purchase returns and payroll accrual ready';
end $$;

notify pgrst, 'reload schema';

commit;
