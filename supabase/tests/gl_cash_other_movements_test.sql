-- ============================================================================
-- Test      : gl_cash_other_movements_test.sql
-- Purpose   : يثبت قيود 127: العهد، الحركة اليدوية، والتحويل بين خزنتين.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f gl_cash_other_movements_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * أي فحص بيفشل بيرمي exception (مش warning).
--   * الأرقام متثبتة هنا، مفيش اختيار تلقائي من داتا حقيقية.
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
      ('cash_accounts', 'name'),
      ('cash_accounts', 'type'),
      ('cash_transactions', 'account_id'),
      ('cash_transactions', 'amount'),
      ('cash_transactions', 'company_id'),
      ('cash_transactions', 'direction'),
      ('cash_transactions', 'notes'),
      ('cash_transactions', 'recorded_by'),
      ('cash_transactions', 'reference'),
      ('cash_transactions', 'source_id'),
      ('cash_transactions', 'source_type'),
      ('cash_transactions', 'transaction_date'),
      ('cash_transactions', 'treasury_id'),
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
      ('gl_journal_lines', 'entry_id'),
      ('treasuries', 'company_id'),
      ('treasuries', 'id'),
      ('treasuries', 'kind'),
      ('treasuries', 'name')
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

do $$
declare
  v_company_id  uuid := 'c1e86976-6aa6-4878-bc82-5dbae0633848';
  v_cash        uuid;
  v_bank        uuid;
  v_actor       uuid;
  v_pair        uuid := gen_random_uuid();
  v_ct          uuid;
  v_entry       uuid;
  v_debit       numeric;
  v_credit      numeric;
  v_bal         numeric;
  v_acct_1203   uuid;
  v_acct_1299   uuid;
  v_code_cash   text;
  v_code_bank   text;
  v_treasury    uuid;
begin
  if not exists (select 1 from public.gl_accounts where company_id = v_company_id) then
    raise exception 'الشركة % ملهاش شجرة حسابات', v_company_id;
  end if;
  if not exists (select 1 from public.gl_accounts
                  where company_id = v_company_id and code = '1203') then
    raise exception 'حساب 1203 مش موجود — 127 ما اتنفذش؟';
  end if;

  select id into v_acct_1203 from public.gl_accounts
   where company_id = v_company_id and code = '1203';
  select id into v_acct_1299 from public.gl_accounts
   where company_id = v_company_id and code = '1299';

  select id into v_cash from public.cash_accounts
   where company_id = v_company_id and type = 'cash'
   order by created_at nulls last, id limit 1;
  if v_cash is null then
    raise exception 'مفيش حساب خزنة نقدي للشركة %', v_company_id;
  end if;

  -- حساب بنكي للاختبار (بيترجع مع الـrollback)
  select id into v_bank from public.cash_accounts
   where company_id = v_company_id and type <> 'cash'
   order by created_at nulls last, id limit 1;
  if v_bank is null then
    -- PATCHED by DevOps: cash_accounts مفيهاش opening_balance.
    insert into public.cash_accounts (company_id, name, type)
    values (v_company_id, 'بنك اختبار 127', 'bank')
    returning id into v_bank;
  end if;

  -- PATCHED by DevOps: profiles مفيهاش id ولا company_id.
  select user_id into v_actor from public.company_members
   where company_id = v_company_id and is_active order by (role='owner') desc limit 1;
  -- PATCHED by DevOps: قيد custody_transfer بيطلب treasury_id غير فاضي.
  select id into v_treasury from public.treasuries where company_id = v_company_id limit 1;
  if v_treasury is null then
    insert into public.treasuries (company_id, name, kind)
    values (v_company_id, 'خزنة اختبار 127', 'main') returning id into v_treasury;
  end if;
  v_code_cash := public.gl_cash_code_for_cash_account(v_company_id, v_cash);
  v_code_bank := public.gl_cash_code_for_cash_account(v_company_id, v_bank);
  if v_code_cash = v_code_bank then
    raise exception 'الخزنة والبنك على نفس حساب الدفتر (%) — الاختبار مش هيفرق', v_code_cash;
  end if;

  perform set_config('hesaby.cash_shift_guard', 'off', true);

  -- ------------------------------------------------------------------------
  -- 1) عهدة: خروج 300 ثم توريد 300
  -- ------------------------------------------------------------------------
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date, treasury_id
  ) values (
    v_company_id, v_cash, 'out', 300, 'custody_transfer_out', 'TEST-CUST-300',
    'خروج عهدة اختبار', v_actor, now(), v_treasury
  ) returning id into v_ct;

  select id into v_entry from public.gl_journal_entries
   where company_id = v_company_id and source_type = 'custody_transfer'
     and source_id = v_ct and reversal_of is null;
  if v_entry is null then
    raise exception 'خروج عهدة 300 ما رحّلش قيد';
  end if;
  if not exists (select 1 from public.gl_journal_lines l
                  where l.entry_id = v_entry and l.account_id = v_acct_1203
                    and l.debit = 300) then
    raise exception 'قيد خروج العهدة مش مدين 1203 بـ300';
  end if;
  if not exists (select 1 from public.gl_journal_lines l
                   join public.gl_accounts a on a.id = l.account_id
                  where l.entry_id = v_entry and a.code = v_code_cash
                    and l.credit = 300) then
    raise exception 'قيد خروج العهدة مش دائن النقدية بـ300';
  end if;

  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date, treasury_id
  ) values (
    v_company_id, v_cash, 'in', 300, 'custody_transfer_in', 'TEST-CUST-IN-300',
    'توريد عهدة اختبار', v_actor, now(), v_treasury
  ) returning id into v_ct;

  select id into v_entry from public.gl_journal_entries
   where company_id = v_company_id and source_type = 'custody_transfer'
     and source_id = v_ct and reversal_of is null;
  if v_entry is null then
    raise exception 'توريد عهدة 300 ما رحّلش قيد';
  end if;
  if not exists (select 1 from public.gl_journal_lines l
                  where l.entry_id = v_entry and l.account_id = v_acct_1203
                    and l.credit = 300) then
    raise exception 'قيد توريد العهدة مش دائن 1203 بـ300';
  end if;

  -- ------------------------------------------------------------------------
  -- 2) حركة يدوية: 150 خارج و50 داخل → رصيد 1299 = 100
  -- ------------------------------------------------------------------------
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date
  ) values (
    v_company_id, v_cash, 'out', 150, 'manual', 'TEST-MAN-150',
    'حركة يدوية اختبار', v_actor, now()
  ) returning id into v_ct;

  select id into v_entry from public.gl_journal_entries
   where company_id = v_company_id and source_type = 'cash_manual'
     and source_id = v_ct and reversal_of is null;
  if v_entry is null then
    raise exception 'الحركة اليدوية 150 ما رحّلتش قيد';
  end if;
  select coalesce(sum(l.debit), 0), coalesce(sum(l.credit), 0)
    into v_debit, v_credit
    from public.gl_journal_lines l where l.entry_id = v_entry;
  if v_debit <> v_credit or v_debit <> 150 then
    raise exception 'قيد الحركة اليدوية غلط: مدين % دائن %', v_debit, v_credit;
  end if;

  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date
  ) values (
    v_company_id, v_cash, 'in', 50, 'manual', 'TEST-MAN-IN-50',
    'حركة يدوية اختبار', v_actor, now()
  ) returning id into v_ct;

  v_bal := public.gl_unclassified_cash_balance(v_company_id);
  -- 150 (خارج) − 50 (داخل) = 100 مدين على 1299
  if v_bal <> 100 then
    raise exception 'رصيد 1299 المفروض 100 وطلع %', v_bal;
  end if;

  -- ------------------------------------------------------------------------
  -- 3) تحويل من الخزنة للبنك: قيد واحد 1101 → 1102
  -- ------------------------------------------------------------------------
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, source_id,
    reference, notes, recorded_by, transaction_date
  ) values (
    v_company_id, v_cash, 'out', 400, 'transfer', v_pair, 'TEST-TRF-400',
    'تحويل اختبار', v_actor, now()
  );

  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, source_id,
    reference, notes, recorded_by, transaction_date
  ) values (
    v_company_id, v_bank, 'in', 400, 'transfer', v_pair, 'TEST-TRF-400',
    'تحويل اختبار', v_actor, now()
  );

  select count(*) into v_debit from public.gl_journal_entries
   where company_id = v_company_id and source_type = 'transfer'
     and source_id = v_pair and reversal_of is null;
  if v_debit <> 1 then
    raise exception 'التحويل لازم يطلع قيد واحد، طلع %', v_debit;
  end if;

  select id into v_entry from public.gl_journal_entries
   where company_id = v_company_id and source_type = 'transfer'
     and source_id = v_pair and reversal_of is null;
  if not exists (select 1 from public.gl_journal_lines l
                   join public.gl_accounts a on a.id = l.account_id
                  where l.entry_id = v_entry and a.code = v_code_bank
                    and l.debit = 400) then
    raise exception 'قيد التحويل مش مدين البنك (%) بـ400', v_code_bank;
  end if;
  if not exists (select 1 from public.gl_journal_lines l
                   join public.gl_accounts a on a.id = l.account_id
                  where l.entry_id = v_entry and a.code = v_code_cash
                    and l.credit = 400) then
    raise exception 'قيد التحويل مش دائن الخزنة (%) بـ400', v_code_cash;
  end if;

  -- ------------------------------------------------------------------------
  -- 4) تحويل بين خزنتين على نفس حساب الدفتر: مفيش قيد خالص
  -- ------------------------------------------------------------------------
  v_pair := gen_random_uuid();
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, source_id,
    reference, recorded_by, transaction_date
  ) values (
    v_company_id, v_cash, 'out', 60, 'transfer', v_pair, 'TEST-TRF-SAME',
    v_actor, now()
  );
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, source_id,
    reference, recorded_by, transaction_date
  ) values (
    v_company_id, v_cash, 'in', 60, 'transfer', v_pair, 'TEST-TRF-SAME',
    v_actor, now()
  );

  select count(*) into v_debit from public.gl_journal_entries
   where company_id = v_company_id and source_type = 'transfer'
     and source_id = v_pair;
  if v_debit <> 0 then
    raise exception 'تحويل بين نفس الحساب عمل % قيد (المفروض صفر)', v_debit;
  end if;

  -- ------------------------------------------------------------------------
  -- 5) حركة يدوية صادرة بطرف مقابل 5201 «مصروفات عمومية»
  --    ده الافتراضي الجديد للصادر في شاشة الحركة اليدوية. المطلوب: مدين
  --    5201 / دائن النقدية، والقيد متوازن.
  -- ------------------------------------------------------------------------
  if not exists (select 1 from public.gl_accounts
                  where company_id = v_company_id and code = '5201') then
    raise exception 'حساب 5201 مش موجود في شجرة الحسابات';
  end if;

  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date, counterpart_code
  ) values (
    v_company_id, v_cash, 'out', 150, 'manual', 'TEST-MAN-5201',
    'صرف يدوي على حساب المصروف', v_actor, now(), '5201'
  ) returning id into v_ct;

  select id into v_entry from public.gl_journal_entries
   where company_id = v_company_id and source_type = 'cash_manual'
     and source_id = v_ct and reversal_of is null;
  if v_entry is null then
    raise exception 'الحركة اليدوية على 5201 ما رحّلتش قيد';
  end if;
  if not exists (select 1 from public.gl_journal_lines l
                   join public.gl_accounts a on a.id = l.account_id
                  where l.entry_id = v_entry and a.code = '5201'
                    and l.debit = 150) then
    raise exception 'قيد الصرف اليدوي مش مدين 5201 بـ150';
  end if;
  if not exists (select 1 from public.gl_journal_lines l
                   join public.gl_accounts a on a.id = l.account_id
                  where l.entry_id = v_entry and a.code = v_code_cash
                    and l.credit = 150) then
    raise exception 'قيد الصرف اليدوي مش دائن النقدية بـ150';
  end if;
  select coalesce(sum(l.debit), 0), coalesce(sum(l.credit), 0)
    into v_debit, v_credit
    from public.gl_journal_lines l where l.entry_id = v_entry;
  if v_debit <> v_credit or v_debit <> 150 then
    raise exception 'قيد 5201 مش متوازن: مدين % دائن %', v_debit, v_credit;
  end if;

  raise notice 'كل فحوصات 127 نجحت (عهد 300، يدوي 150/50، تحويل 400، تحويل نفس الحساب صفر، صرف يدوي 5201 متوازن)';
end;
$$;

rollback;
