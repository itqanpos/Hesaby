-- ============================================================================
-- Migration : 202612150126_gl_employee_advances.sql
-- Purpose   : السلف مالهاش أي أثر محاسبي. الحركة بتطلع من الخزنة وخلاص.
--
-- Problem (measured, not assumed)
--   `cash_transactions` فيها `source_type = 'advance'`، ومفيش ولا قيد واحد
--   في `gl_journal_entries` بالـsource_type ده. يعني:
--     * حساب النقدية في الدفتر أعلى من الحقيقة بمقدار كل سلفة اتصرفت،
--     * ومفيش أصل «سلف الموظفين» يتقفل لما السلفة تتخصم من الراتب،
--     * ومصروف الرواتب أقل من الحقيقة بمقدار الخصم، لأن الـaccrual بيتسجل
--       بـ`net_amount` (بعد خصم السلفة) والسلفة نفسها مش بتتقفل.
--
-- What this migration does (كل حاجة إضافية، مفيش دالة موجودة بتتغير)
--   1) حساب أصل جديد `1202 سلف الموظفين` لكل شركة عندها شجرة حسابات.
--   2) تريجر على `cash_transactions` لأي حركة `source_type='advance'`:
--      صرف (out) → مدين سلف الموظفين / دائن النقدية.
--      تحصيل أو استرداد (in) → مدين النقدية / دائن سلف الموظفين.
--   3) تريجر على `employee_salaries` في لحظة «اتدفع الراتب»: قيد إضافي
--      بمقدار `advances_deducted` — مدين الرواتب والأجور / دائن سلف الموظفين.
--      القيد ده مستقل تمامًا عن قيد الاستحقاق وقيد الصرف الموجودين، فمجموع
--      الثلاثة بيطلع: مصروف = الإجمالي، نقدية = الصافي المدفوع، السلفة = صفر.
--   4) دوال backfill منفصلة بـdry-run، بتتنفذ بأمر صريح ومش جزء من التريجر.
--
-- Idempotent
--   `_gl_post_entry_core` بترجع القيد الموجود لو نفس (company, source_type,
--   source_id) اتسجل قبل كده، فإعادة التشغيل أو إعادة النشر مش بتعمل قيد تاني.
--   الـsource_id للحركة النقدية هو رقم الحركة نفسها (`cash_transactions.id`)،
--   ولسطر الراتب هو رقم الراتب (`employee_salaries.id`)، فمفيش تصادم بين
--   الصرف والخصم.
--
-- Safe to re-run.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 0) تحقق من الشكل اللي الميجريشن ده مبني عليه
--    لو العمود مش موجود، الميجريشن بيقف بدل ما يترحّل بتريجر بيقع في كل حركة.
-- ----------------------------------------------------------------------------
do $$
declare
  v_missing text[] := array[]::text[];
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'cash_transactions'
       and column_name = 'source_type'
  ) then
    v_missing := v_missing || 'cash_transactions.source_type';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'cash_transactions'
       and column_name = 'account_id'
  ) then
    v_missing := v_missing || 'cash_transactions.account_id';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'cash_transactions'
       and column_name = 'direction'
  ) then
    v_missing := v_missing || 'cash_transactions.direction';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'cash_transactions'
       and column_name = 'transaction_date'
  ) then
    v_missing := v_missing || 'cash_transactions.transaction_date';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'employee_salaries'
       and column_name = 'advances_deducted'
  ) then
    v_missing := v_missing || 'employee_salaries.advances_deducted';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'employee_salaries'
       and column_name = 'paid_at'
  ) then
    v_missing := v_missing || 'employee_salaries.paid_at';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'gl_accounts'
       and column_name = 'cash_account_id'
  ) then
    v_missing := v_missing || 'gl_accounts.cash_account_id';
  end if;
  if exists (select 1 from unnest(v_missing) m)
     and (select count(*) from unnest(v_missing) m) > 0 then
    raise exception
      '202612150126 was built on a schema that has these columns; missing: %',
      array_to_string(v_missing, ', ')
      using errcode = '42703';
  end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 0b) توسيع قايمة source_type في اليومية
--    `gl_journal_entries_source_type_check` (آخر تعريف في 202612140101) مفيهوش
--    'advance' ولا 'payroll_advance_offset'، فأي محاولة ترحيل كانت هترفض
--    بـcheck violation — وده كمان دليل إن السلف عمرها ما اترحلت.
--    بنشيل ونضيف بنفس القيم القديمة + الجداد، من غير ما نشيل أي قيمة موجودة.
-- ----------------------------------------------------------------------------
alter table public.gl_journal_entries
  drop constraint if exists gl_journal_entries_source_type_check;

alter table public.gl_journal_entries
  add constraint gl_journal_entries_source_type_check
  check (source_type in (
    'sale', 'sale_return', 'purchase', 'purchase_return',
    'customer_payment', 'supplier_payment', 'expense', 'payroll',
    'payroll_payment', 'stock_adjustment', 'opening', 'manual',
    'advance', 'payroll_advance_offset'
  ));

-- ----------------------------------------------------------------------------
-- 1) حساب «سلف الموظفين»
--    أصل (مدين): السلفة فلوس خرجت وبقى لها حق على الموظف، مش مصروف.
--    بنضيفه للشركات اللي عندها شجرة حسابات بس — شركة من غير شجرة مش بتترحّل
--    أصلًا (gl_ready = false) وكل دوال الترحيل بترجع من غير ما تعمل حاجة.
-- ----------------------------------------------------------------------------
insert into public.gl_accounts (company_id, code, name, kind, normal_side)
select a.company_id, '1202', 'سلف الموظفين', 'asset', 'debit'
  from (select distinct company_id from public.gl_accounts) a
on conflict (company_id, code) do nothing;

-- الشركات اللي بتتعمل بعد كده: شجرة الحسابات بتتزرع من `_gl_seed_chart_core`
-- اللي مش عارفين 1202، فبنتأكد من الحساب في أي ترحيل سلفة بدل ما نعيد تعريف
-- دالة موجودة. وزرع عند إنشاء الشركة كذلك، عشان الحساب يبان في الشجرة من
-- أول يوم مش أول سلفة.
create or replace function public.gl_ensure_advance_account(p_company_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if not exists (select 1 from public.gl_accounts where company_id = p_company_id) then
    -- مفيش شجرة أصلًا: مفيش ترحيل، فمفيش حساب نضيفه.
    return;
  end if;
  insert into public.gl_accounts (company_id, code, name, kind, normal_side)
  values (p_company_id, '1202', 'سلف الموظفين', 'asset', 'debit')
  on conflict (company_id, code) do nothing;
end;
$function$;

revoke all on function public.gl_ensure_advance_account(uuid)
  from public, anon, authenticated;

create or replace function public.zz_gl_seed_advance_account()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  perform public.gl_ensure_advance_account(new.id);
  return null;
end;
$function$;

revoke all on function public.zz_gl_seed_advance_account()
  from public, anon, authenticated;

drop trigger if exists zz_gl_companies_seed_advance_account on public.companies;
create trigger zz_gl_companies_seed_advance_account
  after insert on public.companies
  for each row execute function public.zz_gl_seed_advance_account();

-- ----------------------------------------------------------------------------
-- 2) كود حساب النقدية في الدفتر من حساب الخزنة
--    `cash_transactions.account_id` بيشاور على `cash_accounts`، والربط بالدفتر
--    موجود في `gl_accounts.cash_account_id`. لو مش مربوط، بنرجع للكود الافتراضي
--    حسب نوع الحساب — نفس منطق `gl_cash_code_for_method`.
-- ----------------------------------------------------------------------------
create or replace function public.gl_cash_code_for_cash_account(
  p_company_id uuid,
  p_cash_account_id uuid
)
returns text
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_code text;
  v_type text;
begin
  if p_cash_account_id is not null then
    select code into v_code
      from public.gl_accounts
     where company_id = p_company_id
       and cash_account_id = p_cash_account_id;
    if v_code is not null then
      return v_code;
    end if;

    select type into v_type
      from public.cash_accounts
     where id = p_cash_account_id
       and company_id = p_company_id;
  end if;

  if v_type is not null and v_type <> 'cash' then
    return '1102';
  end if;
  return '1101';
end;
$function$;

revoke all on function public.gl_cash_code_for_cash_account(uuid, uuid)
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 3) قيد حركة السلفة النقدية
-- ----------------------------------------------------------------------------
create or replace function public.gl_advance_cash_lines(
  p_company_id uuid,
  p_cash_account_id uuid,
  p_direction text,
  p_amount numeric,
  p_memo text
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_cash text;
begin
  v_cash := public.gl_cash_code_for_cash_account(p_company_id, p_cash_account_id);

  if coalesce(p_amount, 0) <= 0 then
    return null;
  end if;

  if p_direction = 'in' then
    -- تحصيل أو استرداد سلفة: النقدية بتزيد والأصل بيتقفل.
    return jsonb_build_array(
      jsonb_build_object('account', v_cash, 'debit', p_amount, 'credit', 0,
                         'memo', p_memo),
      jsonb_build_object('account', '1202', 'debit', 0, 'credit', p_amount)
    );
  end if;

  -- صرف سلفة: النقدية بتنقص والأصل بيتفتح.
  return jsonb_build_array(
    jsonb_build_object('account', '1202', 'debit', p_amount, 'credit', 0,
                       'memo', p_memo),
    jsonb_build_object('account', v_cash, 'debit', 0, 'credit', p_amount)
  );
end;
$function$;

revoke all on function public.gl_advance_cash_lines(uuid, uuid, text, numeric, text)
  from public, anon, authenticated;

create or replace function public.gl_post_advance_cash(p_cash_transaction_id uuid)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_row   public.cash_transactions%rowtype;
  v_lines jsonb;
begin
  select * into v_row from public.cash_transactions
   where id = p_cash_transaction_id;
  if v_row.id is null then
    return null;
  end if;
  if v_row.source_type is distinct from 'advance' then
    return null;
  end if;
  if coalesce(v_row.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_row.company_id) then
    return null;
  end if;

  perform public.gl_ensure_advance_account(v_row.company_id);

  v_lines := public.gl_advance_cash_lines(
    v_row.company_id,
    v_row.account_id,
    coalesce(v_row.direction, 'out'),
    v_row.amount,
    coalesce(v_row.reference, v_row.notes, 'سلفة موظف')
  );
  if v_lines is null then
    return null;
  end if;

  return public._gl_post_entry_core(
    v_row.company_id,
    coalesce(v_row.transaction_date, now()),
    'advance',
    v_row.id,
    v_lines,
    'سلفة موظف: ' || coalesce(v_row.reference, v_row.notes, ''),
    null
  );
end;
$function$;

revoke all on function public.gl_post_advance_cash(uuid)
  from public, anon, authenticated;

create or replace function public.gl_trigger_cash_advance()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  begin
    perform public.gl_post_advance_cash(new.id);
  exception when others then
    -- الترحيل ما يمنعش الحركة نفسها: الفلوس اتحركت فعلًا. الفشل بيتسجل في
    -- gl_posting_errors و`gl_retry_posting` بيعيد المحاولة.
    perform public.gl_record_error(new.company_id, 'advance', new.id, sqlerrm);
  end;
  return null;
end;
$function$;

revoke all on function public.gl_trigger_cash_advance()
  from public, anon, authenticated;

drop trigger if exists trg_gl_cash_advance on public.cash_transactions;
create trigger trg_gl_cash_advance
  after insert on public.cash_transactions
  for each row
  when (new.source_type = 'advance')
  execute function public.gl_trigger_cash_advance();

-- ----------------------------------------------------------------------------
-- 4) خصم السلفة من الراتب بيقفل الأصل
--    قيد مستقل: مدين الرواتب والأجور / دائن سلف الموظفين. بيترحّل في لحظة
--    تحويل الراتب لـ«مدفوع» و`advances_deducted > 0`.
-- ----------------------------------------------------------------------------
create or replace function public.gl_post_salary_advance_offset(p_salary_id uuid)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_salary public.employee_salaries%rowtype;
  v_amount numeric(15, 4);
begin
  select * into v_salary from public.employee_salaries where id = p_salary_id;
  if v_salary.id is null then
    return null;
  end if;
  if v_salary.paid_at is null then
    return null;
  end if;

  v_amount := coalesce(v_salary.advances_deducted, 0);
  if v_amount <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_salary.company_id) then
    return null;
  end if;

  perform public.gl_ensure_advance_account(v_salary.company_id);

  return public._gl_post_entry_core(
    v_salary.company_id,
    v_salary.paid_at,
    'payroll_advance_offset',
    v_salary.id,
    jsonb_build_array(
      jsonb_build_object('account', '5301', 'debit', v_amount, 'credit', 0,
                         'memo', 'سلفة مخصومة من الراتب')
        || public.gl_party('employee', v_salary.employee_id),
      jsonb_build_object('account', '1202', 'debit', 0, 'credit', v_amount)
        || public.gl_party('employee', v_salary.employee_id)
    ),
    'خصم سلفة من راتب ' || to_char(v_salary.salary_month, 'YYYY-MM'),
    null
  );
end;
$function$;

revoke all on function public.gl_post_salary_advance_offset(uuid)
  from public, anon, authenticated;

create or replace function public.gl_trigger_salary_advance_offset()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  begin
    if tg_op = 'INSERT' then
      if new.paid_at is not null then
        perform public.gl_post_salary_advance_offset(new.id);
      end if;
    elsif tg_op = 'UPDATE' then
      if new.paid_at is not null and old.paid_at is null then
        perform public.gl_post_salary_advance_offset(new.id);
      end if;
    end if;
  exception when others then
    perform public.gl_record_error(
      new.company_id, 'payroll_advance_offset', new.id, sqlerrm);
  end;
  return null;
end;
$function$;

revoke all on function public.gl_trigger_salary_advance_offset()
  from public, anon, authenticated;

drop trigger if exists trg_gl_salary_advance_offset on public.employee_salaries;
create trigger trg_gl_salary_advance_offset
  after insert or update of paid_at, advances_deducted on public.employee_salaries
  for each row
  execute function public.gl_trigger_salary_advance_offset();

-- ----------------------------------------------------------------------------
-- 5) Backfill — مش بيتنفذ تلقائيًا
--    dry-run بيرجّع العدد والقيمة لكل شركة، والتنفيذ بأمر صريح لكل شركة.
-- ----------------------------------------------------------------------------
create or replace function public.gl_advance_backfill_preview()
returns table (
  company_id   uuid,
  cash_rows    bigint,
  cash_total   numeric,
  salary_rows  bigint,
  salary_total numeric
)
language sql
stable
security definer
set search_path to 'public'
as $function$
  select
    c.id,
    coalesce((
      select count(*) from public.cash_transactions ct
       where ct.company_id = c.id
         and ct.source_type = 'advance'
         and not exists (
           select 1 from public.gl_journal_entries e
            where e.company_id = ct.company_id
              and e.source_type = 'advance'
              and e.source_id = ct.id)
    ), 0),
    coalesce((
      select sum(ct.amount) from public.cash_transactions ct
       where ct.company_id = c.id
         and ct.source_type = 'advance'
         and not exists (
           select 1 from public.gl_journal_entries e
            where e.company_id = ct.company_id
              and e.source_type = 'advance'
              and e.source_id = ct.id)
    ), 0),
    coalesce((
      select count(*) from public.employee_salaries s
       where s.company_id = c.id
         and s.paid_at is not null
         and coalesce(s.advances_deducted, 0) > 0
         and not exists (
           select 1 from public.gl_journal_entries e
            where e.company_id = s.company_id
              and e.source_type = 'payroll_advance_offset'
              and e.source_id = s.id)
    ), 0),
    coalesce((
      select sum(s.advances_deducted) from public.employee_salaries s
       where s.company_id = c.id
         and s.paid_at is not null
         and coalesce(s.advances_deducted, 0) > 0
         and not exists (
           select 1 from public.gl_journal_entries e
            where e.company_id = s.company_id
              and e.source_type = 'payroll_advance_offset'
              and e.source_id = s.id)
    ), 0)
  from public.companies c
  where public.gl_ready(c.id)
  order by c.id;
$function$;

revoke all on function public.gl_advance_backfill_preview()
  from public, anon, authenticated;

create or replace function public.gl_backfill_advances(p_company_id uuid)
returns table (posted int, failed int)
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_id  uuid;
  v_ok  int := 0;
  v_bad int := 0;
begin
  for v_id in
    select ct.id from public.cash_transactions ct
     where ct.company_id = p_company_id
       and ct.source_type = 'advance'
     order by ct.transaction_date, ct.id
  loop
    begin
      if public.gl_post_advance_cash(v_id) is not null then
        v_ok := v_ok + 1;
      end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'advance', v_id, sqlerrm);
    end;
  end loop;

  for v_id in
    select s.id from public.employee_salaries s
     where s.company_id = p_company_id
       and s.paid_at is not null
       and coalesce(s.advances_deducted, 0) > 0
     order by s.salary_month, s.id
  loop
    begin
      if public.gl_post_salary_advance_offset(v_id) is not null then
        v_ok := v_ok + 1;
      end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(
        p_company_id, 'payroll_advance_offset', v_id, sqlerrm);
    end;
  end loop;

  posted := v_ok;
  failed := v_bad;
  return next;
end;
$function$;

revoke all on function public.gl_backfill_advances(uuid)
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 6) تحقق نهائي: التريجرات موجودة والحساب موجود لكل شجرة
-- ----------------------------------------------------------------------------
do $$
declare
  v_triggers int;
  v_charts   int;
  v_accounts int;
begin
  select count(*) into v_triggers
    from pg_trigger
   where not tgisinternal
     and tgname in ('trg_gl_cash_advance', 'trg_gl_salary_advance_offset',
                    'zz_gl_companies_seed_advance_account');
  if v_triggers <> 3 then
    raise exception '202612150126: expected 3 triggers, found %', v_triggers;
  end if;

  select count(distinct company_id) into v_charts from public.gl_accounts;
  select count(distinct company_id) into v_accounts
    from public.gl_accounts where code = '1202';
  if v_accounts < v_charts then
    raise exception
      '202612150126: 1202 missing for % of % charted companies',
      v_charts - v_accounts, v_charts;
  end if;
end;
$$;

commit;
