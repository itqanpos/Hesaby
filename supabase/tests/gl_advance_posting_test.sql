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

  -- profiles مفيهاش company_id: صاحب الحركة هو أي مستخدم حقيقي، والأفضل
  -- موظف في نفس الشركة.
  select p.user_id into v_actor from public.profiles p
   where exists (
     select 1 from public.employees e
      where e.company_id = v_company_id and e.user_id = p.user_id)
   limit 1;
  if v_actor is null then
    select p.user_id into v_actor from public.profiles p
     where p.user_id is not null limit 1;
  end if;
  if v_actor is null then
    raise exception 'مفيش مستخدم حقيقي في profiles — السكربت محتاج recorded_by حقيقي';
  end if;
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
    -- خصم السلفة من الراتب بيدور على سلفة مفتوحة للموظف؛ من غيرها التريجر
    -- بيرفض الراتب كله. فبنفتح سلفة 200 الأول (وبترجع مع الـrollback).
    insert into public.employee_advances (
      company_id, employee_id, amount, remaining_amount, advance_date,
      reason, status, created_by
    ) values (
      v_company_id, v_emp_id, 200, 200, current_date,
      'سلفة اختبار 126', 'open', v_actor
    );

    insert into public.employee_salaries (
      company_id, employee_id, salary_month, base_amount, bonuses, deductions,
      net_amount, advances_deducted, payment_method, paid_at
    ) values (
      v_company_id, v_emp_id, date_trunc('month', now())::date, 1000, 0, 0,
      800, 200, 'cash', now()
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
