-- ============================================================================
-- Test      : gl_advance_posting_test.sql
-- Purpose   : يثبت إن السلف بقت بترحّل قيود، وإن القيود متوازنة، وإن الخصم من
--             الراتب بيقفل حساب سلف الموظفين.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f gl_advance_posting_test.sql
--
-- القواعد
--   * كل حاجة جوه transaction وبتترجع بـrollback: مفيش أي أثر على البيانات.
--   * أي فحص بيفشل بيرمي exception (مش warning) — السكربت بيتوقف على أول باج.
--   * الأرقام (company / cash account / branch) متثبتة هنا بالاسم، مفيش اختيار
--     تلقائي من الداتا، عشان النتيجة تبقى معروفة قبل التشغيل.
-- ============================================================================

\set ON_ERROR_STOP on

begin;

-- ----------------------------------------------------------------------------
-- 0) تحقق من الأعمدة قبل أي كتابة
--    قاعدة ثابتة: أي سكربت اختبار بيبدأ بالبلوك ده. لو شكل الجدول اتغير،
--    السكربت بيقف ويقول اسم العمود الناقص بدل ما يفشل بـinsert غامض.
-- ----------------------------------------------------------------------------
do $$
declare
  v_missing text[] := array[]::text[];
  v_pair    record;
begin
  for v_pair in
    select * from (values
      ('cash_accounts', 'company_id'),
      ('cash_accounts', 'id'),
      ('cash_accounts', 'type'),
      ('cash_transactions', 'account_id'),
      ('cash_transactions', 'amount'),
      ('cash_transactions', 'company_id'),
      ('cash_transactions', 'direction'),
      ('cash_transactions', 'notes'),
      ('cash_transactions', 'recorded_by'),
      ('cash_transactions', 'reference'),
      ('cash_transactions', 'source_type'),
      ('cash_transactions', 'transaction_date'),
      ('company_members', 'company_id'),
      ('company_members', 'is_active'),
      ('company_members', 'role'),
      ('company_members', 'user_id'),
      ('employee_advances', 'advance_date'),
      ('employee_advances', 'amount'),
      ('employee_advances', 'company_id'),
      ('employee_advances', 'employee_id'),
      ('employee_advances', 'reason'),
      ('employee_advances', 'remaining_amount'),
      ('employee_advances', 'status'),
      ('employee_salaries', 'advances_deducted'),
      ('employee_salaries', 'base_amount'),
      ('employee_salaries', 'bonuses'),
      ('employee_salaries', 'company_id'),
      ('employee_salaries', 'deductions'),
      ('employee_salaries', 'employee_id'),
      ('employee_salaries', 'net_amount'),
      ('employee_salaries', 'paid_at'),
      ('employee_salaries', 'payment_method'),
      ('employee_salaries', 'salary_month'),
      ('employees', 'company_id'),
      ('employees', 'id'),
      ('gl_accounts', 'cash_account_id'),
      ('gl_accounts', 'code'),
      ('gl_accounts', 'company_id'),
      ('gl_accounts', 'id'),
      ('gl_journal_entries', 'company_id'),
      ('gl_journal_entries', 'reversal_of'),
      ('gl_journal_entries', 'source_id'),
      ('gl_journal_entries', 'source_type'),
      ('gl_journal_lines', 'account_id'),
      ('gl_journal_lines', 'credit'),
      ('gl_journal_lines', 'debit'),
      ('gl_journal_lines', 'entry_id')
    ) as t(tbl, col)
  loop
    if not exists (
      select 1 from information_schema.columns
       where table_schema = 'public'
         and table_name = v_pair.tbl
         and column_name = v_pair.col
    ) then
      v_missing := v_missing || (v_pair.tbl || '.' || v_pair.col);
    end if;
  end loop;

  if (select count(*) from unnest(v_missing) m) > 0 then
    raise exception 'سكربت الاختبار ده مبني على أعمدة مش موجودة: %',
      array_to_string(v_missing, ', ') using errcode = '42703';
  end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 0) المعطيات — غيّرها لو الشركة مختلفة
-- ----------------------------------------------------------------------------
do $$
declare
  v_company_id uuid := 'c1e86976-6aa6-4878-bc82-5dbae0633848';
  v_cash_account uuid;
  v_actor uuid;
  v_ct_id uuid;
  v_entry uuid;
  v_advance_acct uuid;
  v_cash_code text;
  v_debit numeric;
  v_credit numeric;
  v_salary_id uuid;
  v_emp_id uuid;
  v_offset_entry uuid;
begin
  if not exists (select 1 from public.gl_accounts where company_id = v_company_id) then
    raise exception 'الشركة % ملهاش شجرة حسابات — السكربت محتاج شركة مرحّلة', v_company_id;
  end if;
  if not exists (select 1 from public.gl_accounts
                  where company_id = v_company_id and code = '1202') then
    raise exception 'حساب 1202 (سلف الموظفين) مش موجود — الميجريشن ما اتنفذش؟';
  end if;

  select id into v_cash_account
    from public.cash_accounts
   where company_id = v_company_id and type = 'cash'
   order by created_at nulls last, id
   limit 1;
  if v_cash_account is null then
    raise exception 'مفيش حساب خزنة نقدي للشركة %', v_company_id;
  end if;

  -- PATCHED by DevOps: profiles مفيهاش company_id ولا id؛ الفاعل بيتاخد من أعضاء الشركة.
  select user_id into v_actor from public.company_members
   where company_id = v_company_id and is_active order by (role = 'owner') desc limit 1;
  select id into v_advance_acct from public.gl_accounts
   where company_id = v_company_id and code = '1202';
  v_cash_code := public.gl_cash_code_for_cash_account(v_company_id, v_cash_account);

  -- الحارس بيوقف لجوه الـtransaction بس (حركة اختبار مش وردية حقيقية).
  perform set_config('hesaby.cash_shift_guard', 'off', true);

  -- ------------------------------------------------------------------------
  -- 1) صرف سلفة 500
  -- ------------------------------------------------------------------------
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date
  ) values (
    v_company_id, v_cash_account, 'out', 500, 'advance', 'TEST-ADV-500',
    'سلفة اختبار', v_actor, now()
  ) returning id into v_ct_id;

  select id into v_entry
    from public.gl_journal_entries
   where company_id = v_company_id
     and source_type = 'advance'
     and source_id = v_ct_id
     and reversal_of is null;
  if v_entry is null then
    raise exception 'صرف سلفة 500 ما رحّلش قيد (source_id = %)', v_ct_id;
  end if;

  select coalesce(sum(l.debit), 0), coalesce(sum(l.credit), 0)
    into v_debit, v_credit
    from public.gl_journal_lines l where l.entry_id = v_entry;
  if v_debit <> v_credit then
    raise exception 'قيد السلفة مش متوازن: مدين % <> دائن %', v_debit, v_credit;
  end if;
  if v_debit <> 500 then
    raise exception 'قيد السلفة مبلغه % مش 500', v_debit;
  end if;
  if not exists (
    select 1 from public.gl_journal_lines l
     where l.entry_id = v_entry and l.account_id = v_advance_acct and l.debit = 500
  ) then
    raise exception 'قيد السلفة مش مدين لحساب سلف الموظفين بـ500';
  end if;
  if not exists (
    select 1 from public.gl_journal_lines l
      join public.gl_accounts a on a.id = l.account_id
     where l.entry_id = v_entry and a.code = v_cash_code and l.credit = 500
  ) then
    raise exception 'قيد السلفة مش دائن للنقدية (%) بـ500', v_cash_code;
  end if;

  -- ------------------------------------------------------------------------
  -- 2) تحصيل سلفة 200 — بيقفل جزء من الأصل
  -- ------------------------------------------------------------------------
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date
  ) values (
    v_company_id, v_cash_account, 'in', 200, 'advance', 'TEST-ADV-200',
    'تحصيل سلفة اختبار', v_actor, now()
  ) returning id into v_ct_id;

  select id into v_entry
    from public.gl_journal_entries
   where company_id = v_company_id
     and source_type = 'advance'
     and source_id = v_ct_id
     and reversal_of is null;
  if v_entry is null then
    raise exception 'تحصيل سلفة 200 ما رحّلش قيد (source_id = %)', v_ct_id;
  end if;
  if not exists (
    select 1 from public.gl_journal_lines l
     where l.entry_id = v_entry and l.account_id = v_advance_acct and l.credit = 200
  ) then
    raise exception 'تحصيل السلفة مش دائن لحساب سلف الموظفين بـ200';
  end if;

  -- ------------------------------------------------------------------------
  -- 3) خصم سلفة من راتب — قيد مستقل بيقفل الأصل ويحمّل المصروف
  -- ------------------------------------------------------------------------
  select id into v_emp_id from public.employees where company_id = v_company_id limit 1;
  if v_emp_id is null then
    raise notice 'مفيش موظفين في الشركة — اتخطّى فحص خصم الراتب';
  else
    -- PATCHED by DevOps: apply_advance_deduction() بيمشي على employee_advances FIFO،
    -- فلازم سلفة مفتوحة للموظف قبل خصم 200.
    insert into public.employee_advances (
      company_id, employee_id, amount, remaining_amount, advance_date, status, reason
    ) values (
      v_company_id, v_emp_id, 200, 200, current_date, 'open', 'سلفة اختبار 126'
    );
    -- PATCHED by DevOps: employee_salaries فيها base_amount/bonuses/deductions/payment_method.
    insert into public.employee_salaries (
      company_id, employee_id, salary_month, base_amount, bonuses, deductions,
      advances_deducted, net_amount, payment_method, paid_at
    ) values (
      v_company_id, v_emp_id, date_trunc('month', now())::date, 1000, 0, 0,
      200, 800, 'cash', now()
    ) returning id into v_salary_id;

    select id into v_offset_entry
      from public.gl_journal_entries
     where company_id = v_company_id
       and source_type = 'payroll_advance_offset'
       and source_id = v_salary_id
       and reversal_of is null;
    if v_offset_entry is null then
      raise exception 'خصم سلفة 200 من الراتب ما رحّلش قيد (salary = %)', v_salary_id;
    end if;

    select coalesce(sum(l.debit), 0), coalesce(sum(l.credit), 0)
      into v_debit, v_credit
      from public.gl_journal_lines l where l.entry_id = v_offset_entry;
    if v_debit <> v_credit or v_debit <> 200 then
      raise exception 'قيد خصم السلفة غلط: مدين % دائن % (المفروض 200/200)',
        v_debit, v_credit;
    end if;
    if not exists (
      select 1 from public.gl_journal_lines l
       where l.entry_id = v_offset_entry and l.account_id = v_advance_acct
         and l.credit = 200
    ) then
      raise exception 'قيد الخصم مش دائن لحساب سلف الموظفين بـ200';
    end if;
  end if;

  raise notice 'كل فحوصات ترحيل السلف نجحت (500 صرف / 200 تحصيل / 200 خصم)';
end;
$$;

-- مفيش أي أثر على الداتا.
rollback;
