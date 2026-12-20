-- snapshot_live_functions.sql
--
-- لقطة تعريفات كل دوال public زي ما هي شغالة على قاعدة الإنتاج
-- (2026-12-20). الغرض: الريبو يوصف الإنتاج — مرجع للمراجعة والبناء.
--
-- ⚠️ الملف ده **مرجع فقط**: مفيش أمر تشغيل مقصود فيه، ومحدش يشغّله على
-- القاعدة. الدوال كلها `create or replace function` زي ما طلعت من
-- `pg_get_functiondef`، فلو اتشغّل هيعيد تعريفها بنفس جسمها الحالي.
--
-- اللي بيتحقق منه: 490 دالة، منها 13 مش موجودة في أي migration، و50 جسمها
-- مختلف عن آخر تعريف في الريبو (تقرير الانحراف في نفس الدفعة).

CREATE OR REPLACE FUNCTION public._custody_main_treasury(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_id uuid;
begin
  select id into v_id from treasuries where company_id = p_company_id and kind='main' limit 1;
  if v_id is null then raise exception 'No main treasury for company %', p_company_id; end if;
  return v_id;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public._custody_main_warehouse(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_id uuid;
begin
  select id into v_id from warehouses where company_id = p_company_id and kind='main' limit 1;
  if v_id is null then raise exception 'No main warehouse for company %', p_company_id; end if;
  return v_id;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public._gl_backfill_company_core(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(document text, posted integer, failed integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id  uuid;
  v_ok  int;
  v_bad int;
begin
  if not public.gl_ready(p_company_id) then
    return;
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public._gl_backfill_payroll(p_company_id uuid, p_from timestamp with time zone)
 RETURNS TABLE(posted integer, failed integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public._gl_link_drawer_opening_core(p_company_id uuid, p_cash_transaction_id uuid, p_as_of date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tx        public.cash_transactions%rowtype;
  v_account   public.cash_accounts%rowtype;
  v_gl        public.gl_accounts%rowtype;
  v_capital   public.gl_accounts%rowtype;
  v_existing  public.gl_journal_entries%rowtype;
  v_entry_id  uuid;
  v_date      date;
  v_amount    numeric(15,4);
  v_lines     jsonb;
begin
  select * into v_tx
    from public.cash_transactions ct
   where ct.id = p_cash_transaction_id
     and ct.company_id = p_company_id;
  if v_tx.id is null then
    raise exception 'حركة الخزنة % مش موجودة في الشركة %.',
      p_cash_transaction_id, p_company_id using errcode = '23503';
  end if;

  if v_tx.source_type is distinct from 'opening' then
    raise exception 'الحركة % مش رصيد افتتاحي (نوعها %).', v_tx.id, v_tx.source_type
      using errcode = '23514';
  end if;

  if v_tx.source_id is not null then
    raise exception 'الحركة % مربوطة بقيد بالفعل (%).', v_tx.id, v_tx.source_id
      using errcode = '23505';
  end if;

  v_amount := abs(coalesce(v_tx.amount, 0));
  if v_amount = 0 then
    raise exception 'حركة الافتتاحي % مبلغها صفر.', v_tx.id using errcode = '22023';
  end if;

  select * into v_account
    from public.cash_accounts ca
   where ca.id = v_tx.account_id
     and ca.company_id = p_company_id;
  if v_account.id is null then
    raise exception 'حركة الافتتاحي % على حساب خزنة مش تابع للشركة.', v_tx.id
      using errcode = '23503';
  end if;

  select * into v_gl
    from public.gl_accounts a
   where a.company_id = p_company_id
     and a.cash_account_id = v_account.id;
  if v_gl.id is null then
    raise exception
      'حساب الخزنة «%» مش مربوط بحساب في دليل الحسابات، فمفيش حساب يترحّل عليه.',
      v_account.name using errcode = '23503';
  end if;

  select * into v_capital
    from public.gl_accounts a
   where a.company_id = p_company_id
     and a.code = '3101';
  if v_capital.id is null then
    select * into v_capital
      from public.gl_accounts a
     where a.company_id = p_company_id
       and a.kind = 'equity'
       and a.normal_side = 'credit'
       and a.is_postable
     order by a.code
     limit 1;
  end if;
  if v_capital.id is null then
    raise exception 'مفيش حساب حقوق ملكية في دليل الحسابات.'
      using errcode = '23503';
  end if;

  select * into v_existing
    from public.gl_journal_entries e
   where e.company_id = p_company_id
     and e.source_type = 'opening'
     and e.source_id = p_company_id
     and e.reversal_of is null
   limit 1;
  if v_existing.id is not null then
    raise exception
      'الشركة عندها قيد أرصدة افتتاحية بالفعل (قيد #%). بيتعدّل من شاشة «الأرصدة الافتتاحية»، مش بربط حركة تانية.',
      v_existing.entry_no using errcode = '23514';
  end if;

  v_date := coalesce(p_as_of, v_tx.transaction_date::date,
                     public.gl_fiscal_year_start(p_company_id, current_date));

  if v_tx.direction = 'in' then
    v_lines := jsonb_build_array(
      jsonb_build_object('account', v_gl.code, 'debit', v_amount, 'credit', 0,
                         'memo', 'رصيد افتتاحي للخزنة'),
      jsonb_build_object('account', v_capital.code, 'debit', 0, 'credit', v_amount,
                         'memo', 'رصيد افتتاحي للخزنة')
    );
  else
    v_lines := jsonb_build_array(
      jsonb_build_object('account', v_gl.code, 'debit', 0, 'credit', v_amount,
                         'memo', 'رصيد افتتاحي للخزنة'),
      jsonb_build_object('account', v_capital.code, 'debit', v_amount, 'credit', 0,
                         'memo', 'رصيد افتتاحي للخزنة')
    );
  end if;

  v_entry_id := public._gl_post_entry_core(
    p_company_id,
    (v_date::timestamp + interval '12 hours') at time zone 'UTC',
    'opening',
    p_company_id,
    v_lines,
    'أرصدة افتتاحية ' || to_char(v_date, 'YYYY-MM-DD'),
    null
  );

  -- الربط: لو حد تاني ربطها في نفس اللحظة، مفيش صفوف بتتحدّث ونفشل.
  update public.cash_transactions
     set source_id = v_entry_id
   where id = v_tx.id
     and source_id is null;
  if not found then
    raise exception 'الحركة % ات ربطت بقيد تاني في نفس اللحظة.', v_tx.id
      using errcode = '40001';
  end if;

  return v_entry_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public._gl_post_entry_core(p_company_id uuid, p_entry_date timestamp with time zone, p_source_type text, p_source_id uuid, p_lines jsonb, p_memo text DEFAULT NULL::text, p_reversal_of uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
       and reversal_of is null
       and reversed_by is null;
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public._gl_seed_chart_core(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public._seed_main_treasury(p_company_id uuid, p_amount numeric, p_notes text DEFAULT 'رصيد افتتاحي'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_main uuid;
  v_account uuid;
  v_ref uuid := gen_random_uuid();
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;

  v_main := public._custody_main_treasury(p_company_id);

  -- حساب الخزنة الرئيسية نفسها، مش «أول حساب نشط في الشركة»: الأول كان
  -- ممكن يقع على حساب عهدة مندوب لو اتخلق قبلها.
  select t.cash_account_id into v_account
    from public.treasuries t where t.id = v_main;
  if v_account is null then
    raise exception 'Main treasury % has no cash account', v_main;
  end if;

  -- The opening balance of the main treasury is seeded once in the life of a
  -- company, before any shift exists to hold it. The guard is stood down for
  -- this transaction only (is_local = true), which is the accountant's rule:
  -- the opening balance is allowed without a shift, everything after it is not.
  perform set_config('hesaby.cash_shift_guard', 'off', true);

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account, v_main, 'in', p_amount,
     'opening', v_ref::text, p_notes, auth.uid(), now());

  return jsonb_build_object('reference', v_ref, 'amount', p_amount,
                             'treasury_id', v_main);
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.add_payment_atomic(p_payment jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_id UUID;
    v_idem TEXT;
    v_existing UUID;
    v_party_id UUID;
    v_amount NUMERIC;
    v_type TEXT;
    v_old_bal NUMERIC;
    v_new_bal NUMERIC;
    v_delta NUMERIC;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    v_id       := COALESCE((p_payment->>'id')::uuid, gen_random_uuid());
    v_idem     := NULLIF(p_payment->>'idempotency_key', '');
    v_party_id := NULLIF(p_payment->>'party_id', '')::uuid;
    v_amount   := ABS(COALESCE((p_payment->>'amount')::numeric, 0));
    v_type     := p_payment->>'type';

    IF v_amount <= 0 THEN
        RAISE EXCEPTION 'amount must be > 0' USING errcode='P0006';
    END IF;
    IF v_type NOT IN ('payment_in','payment_out') THEN
        RAISE EXCEPTION 'invalid payment type' USING errcode='P0004';
    END IF;
    IF v_party_id IS NULL THEN
        RAISE EXCEPTION 'party_id required' USING errcode='P0004';
    END IF;

    IF v_idem IS NOT NULL THEN
        SELECT id INTO v_existing FROM transactions
         WHERE tenant_id = v_tenant AND idempotency_key = v_idem LIMIT 1;
        IF FOUND THEN
            RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
        END IF;
    END IF;
    SELECT id INTO v_existing FROM transactions WHERE id = v_id;
    IF FOUND THEN
        RETURN jsonb_build_object('success', true, 'id', v_id, 'deduplicated', true);
    END IF;

    INSERT INTO transactions (
        id, tenant_id, type, amount, party_id, payment_method,
        reference, notes, date, created_by,
        device_id, idempotency_key
    ) VALUES (
        v_id, v_tenant, v_type, v_amount, v_party_id,
        COALESCE(p_payment->>'payment_method', 'cash'),
        p_payment->>'reference',
        p_payment->>'notes',
        COALESCE((p_payment->>'date')::date, CURRENT_DATE),
        auth.uid(),
        p_payment->>'device_id',
        v_idem
    );

    SELECT balance INTO v_old_bal FROM parties
     WHERE id = v_party_id AND tenant_id = v_tenant FOR UPDATE;

    IF FOUND THEN
        v_delta := CASE WHEN v_type = 'payment_in' THEN v_amount ELSE -v_amount END;
        v_new_bal := COALESCE(v_old_bal, 0) + v_delta;
        UPDATE parties
           SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
         WHERE id = v_party_id;
    ELSE
        RAISE EXCEPTION 'Party not found: %', v_party_id USING errcode='P0001';
    END IF;

    RETURN jsonb_build_object('success', true, 'id', v_id);
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.add_rep_visit_plan(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid, p_date date DEFAULT CURRENT_DATE)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_id    uuid;
  v_today date := coalesce(p_date, current_date);
begin
  if not exists (
    select 1 from public.sales_reps sr
     where sr.id = p_sales_rep_id
       and sr.company_id = p_company_id
       and sr.user_id = auth.uid()
       and sr.is_active = true
  ) then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  insert into public.rep_visit_plan
    (company_id, sales_rep_id, customer_id, plan_date, source, created_by)
  values
    (p_company_id, p_sales_rep_id, p_customer_id, v_today, 'rep', auth.uid())
  on conflict (company_id, sales_rep_id, customer_id, plan_date)
  do update set status = 'planned', source = 'rep', updated_at = now()
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_aal()
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select coalesce(nullif(current_setting('request.jwt.claims', true)::json ->> 'aal', ''), 'aal1');
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_app_config_set(p_maintenance_mode boolean DEFAULT NULL::boolean, p_maintenance_message text DEFAULT NULL::text, p_announcement_text text DEFAULT NULL::text, p_announcement_visible boolean DEFAULT NULL::boolean, p_announcement_severity text DEFAULT NULL::text, p_feature_flags jsonb DEFAULT NULL::jsonb, p_reason text DEFAULT NULL::text)
 RETURNS app_config
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before public.app_config;
  v_after  public.app_config;
begin
  perform public.require_admin_permission('settings.write');

  select * into v_before from public.app_config order by updated_at desc limit 1;
  if v_before.id is null then
    raise exception 'app_config row not found' using errcode = 'P0002';
  end if;

  update public.app_config
     set maintenance_mode     = coalesce(p_maintenance_mode, maintenance_mode),
         maintenance_message  = coalesce(p_maintenance_message, maintenance_message),
         announcement_text    = coalesce(p_announcement_text, announcement_text),
         announcement_visible = coalesce(p_announcement_visible, announcement_visible),
         announcement_severity = coalesce(p_announcement_severity, announcement_severity),
         feature_flags        = coalesce(p_feature_flags, feature_flags),
         updated_at           = now(),
         updated_by           = auth.uid()
   where id = v_before.id
  returning * into v_after;

  perform public.admin_audit(
    p_action       => 'settings.app_config',
    p_entity_type  => 'app_config',
    p_entity_id    => null,
    p_entity_label => 'app_config',
    p_reason       => p_reason,
    p_before       => to_jsonb(v_before),
    p_after        => to_jsonb(v_after)
  );

  return v_after;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_approve_stock_request(p_company_id uuid, p_request_id uuid, p_admin_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_req record;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;

  select * into v_req from custody_stock_requests where id = p_request_id and company_id = p_company_id;
  if v_req is null then raise exception 'Request not found'; end if;
  if v_req.status != 'pending' then raise exception 'Request already processed'; end if;

  perform public.custody_transfer_stock(p_company_id, v_req.sales_rep_id, 'assign', v_req.items, 'Approved: ' || p_request_id);

  update custody_stock_requests set status = 'approved', admin_notes = p_admin_notes, updated_at = now() where id = p_request_id;
  return jsonb_build_object('status', 'approved');
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_audit(p_action text, p_entity_type text, p_entity_id uuid, p_entity_label text DEFAULT NULL::text, p_reason text DEFAULT NULL::text, p_before jsonb DEFAULT NULL::jsonb, p_after jsonb DEFAULT NULL::jsonb, p_metadata jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id       uuid;
  v_actor    uuid := auth.uid();
  v_email    text;
  v_kind     text := case
                       when coalesce(current_setting('app.actor_kind', true), '') = 'automation'
                         then 'automation'
                       else 'human'
                     end;
  v_approved text := nullif(current_setting('app.approved_by_email', true), '');
begin
  if v_actor is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  select u.email into v_email from auth.users u where u.id = v_actor;

  insert into public.audit_logs (
    actor_user_id, actor_email, actor_kind, approved_by_email, action,
    entity_type, entity_id, entity_label, reason,
    before_state, after_state, metadata,
    ip_address, session_id, user_agent
  ) values (
    v_actor, v_email, v_kind, v_approved, p_action,
    p_entity_type, p_entity_id, p_entity_label, p_reason,
    p_before, p_after, p_metadata,
    public.request_header('x-forwarded-for')::inet,
    public.request_header('x-session-id'),
    public.request_header('user-agent')
  )
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_audit_logs(p_action_prefix text DEFAULT NULL::text, p_entity_type text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, created_at timestamp with time zone, actor_user_id uuid, actor_email text, actor_kind text, approved_by_email text, action text, entity_type text, entity_id uuid, entity_label text, reason text, before_state jsonb, after_state jsonb, metadata jsonb, ip_address inet, session_id text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('audit.read');

  return query
  select al.id, al.created_at, al.actor_user_id, al.actor_email,
         al.actor_kind, al.approved_by_email,
         al.action, al.entity_type, al.entity_id, al.entity_label, al.reason,
         al.before_state, al.after_state, al.metadata,
         al.ip_address, al.session_id
    from public.audit_logs al
   where (p_action_prefix is null or al.action like p_action_prefix || '%')
     and (p_entity_type is null or al.entity_type = p_entity_type)
     and (p_search is null or length(trim(p_search)) = 0
          or al.entity_label ilike '%' || p_search || '%'
          or al.actor_email ilike '%' || p_search || '%'
          or al.reason ilike '%' || p_search || '%')
   order by al.created_at desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_block_device(p_device_id uuid, p_block boolean, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor  uuid := auth.uid();
  v_before jsonb;
  v_after  jsonb;
  v_email  text;
begin
  perform public.require_admin_permission('devices.write');

  if p_block and (p_reason is null or length(trim(p_reason)) = 0) then
    raise exception 'سبب الحجب مطلوب' using errcode = '22023';
  end if;

  select to_jsonb(d.*) into v_before from public.user_devices d where d.id = p_device_id;
  if v_before is null then
    raise exception 'device not found' using errcode = 'P0002';
  end if;

  update public.user_devices
     set is_blocked     = p_block,
         blocked_at     = case when p_block then now() else null end,
         blocked_by     = case when p_block then v_actor else null end,
         blocked_reason = case when p_block then p_reason else null end
   where id = p_device_id
  returning to_jsonb(user_devices.*) into v_after;

  select u.email into v_email from auth.users u where u.id = (v_before->>'user_id')::uuid;

  perform public.admin_audit(
    p_action       => case when p_block then 'device.block' else 'device.unblock' end,
    p_entity_type  => 'device',
    p_entity_id    => p_device_id,
    p_entity_label => v_email,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_campaign_send(p_title text, p_body text, p_audience text DEFAULT 'all'::text, p_company_ids uuid[] DEFAULT NULL::uuid[], p_user_ids uuid[] DEFAULT NULL::uuid[], p_type text DEFAULT 'platform'::text, p_severity text DEFAULT 'info'::text, p_route text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor    uuid := auth.uid();
  v_campaign uuid;
  v_row      record;
  v_count    int := 0;
begin
  perform public.require_admin_permission('notifications.send');

  if p_title is null or p_body is null or length(trim(p_title)) = 0 or length(trim(p_body)) = 0 then
    raise exception 'العنوان والنص مطلوبان' using errcode = '22023';
  end if;
  if p_audience not in ('all', 'companies', 'users') then
    raise exception 'جمهور غير معروف: %', p_audience using errcode = '22023';
  end if;
  if p_audience = 'companies' and (p_company_ids is null or array_length(p_company_ids, 1) is null) then
    raise exception 'اختر شركة واحدة على الأقل' using errcode = '22023';
  end if;
  if p_audience = 'users' and (p_user_ids is null or array_length(p_user_ids, 1) is null) then
    raise exception 'اختر مستخدمًا واحدًا على الأقل' using errcode = '22023';
  end if;

  insert into public.notification_campaigns (
    title, body, audience, company_ids, user_ids, type, severity, route, status, created_by, sent_at
  ) values (
    p_title, p_body, p_audience, p_company_ids, p_user_ids,
    p_type, p_severity, p_route, 'sent', v_actor, now()
  )
  returning id into v_campaign;

  if p_audience = 'all' then
    for v_row in select id from public.companies where not coalesce(is_suspended, false) loop
      begin
        perform public.notify_company(
          p_company_id => v_row.id, p_type => p_type, p_severity => p_severity,
          p_title => p_title, p_body => p_body, p_route => p_route,
          p_entity_id => v_campaign, p_dedupe_key => 'campaign:' || v_campaign::text
        );
        insert into public.notification_deliveries (campaign_id, company_id, status)
        values (v_campaign, v_row.id, 'sent');
        v_count := v_count + 1;
      exception when others then
        insert into public.notification_deliveries (campaign_id, company_id, status, error)
        values (v_campaign, v_row.id, 'failed', sqlerrm);
      end;
    end loop;

  elsif p_audience = 'companies' then
    for v_row in select unnest(p_company_ids) as id loop
      begin
        perform public.notify_company(
          p_company_id => v_row.id, p_type => p_type, p_severity => p_severity,
          p_title => p_title, p_body => p_body, p_route => p_route,
          p_entity_id => v_campaign, p_dedupe_key => 'campaign:' || v_campaign::text
        );
        insert into public.notification_deliveries (campaign_id, company_id, status)
        values (v_campaign, v_row.id, 'sent');
        v_count := v_count + 1;
      exception when others then
        insert into public.notification_deliveries (campaign_id, company_id, status, error)
        values (v_campaign, v_row.id, 'failed', sqlerrm);
      end;
    end loop;

  else
    for v_row in select unnest(p_user_ids) as id loop
      begin
        perform public.notify_user(
          p_company_id => null, p_user_id => v_row.id, p_type => p_type, p_severity => p_severity,
          p_title => p_title, p_body => p_body, p_route => p_route,
          p_entity_id => v_campaign, p_dedupe_key => 'campaign:' || v_campaign::text
        );
        insert into public.notification_deliveries (campaign_id, user_id, status)
        values (v_campaign, v_row.id, 'sent');
        v_count := v_count + 1;
      exception when others then
        insert into public.notification_deliveries (campaign_id, user_id, status, error)
        values (v_campaign, v_row.id, 'failed', sqlerrm);
      end;
    end loop;
  end if;

  perform public.admin_audit(
    p_action       => 'notifications.campaign_send',
    p_entity_type  => 'notification_campaign',
    p_entity_id    => v_campaign,
    p_entity_label => p_title,
    p_reason       => null,
    p_after        => jsonb_build_object('audience', p_audience, 'delivered', v_count)
  );

  return v_campaign;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_companies_over_limit()
 RETURNS TABLE(company_id uuid, company_name text, exceeded text, usage jsonb, limits jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  r record;
  s jsonb;
begin
  perform public.require_admin_permission('companies.read');

  for r in select id from public.companies where not is_suspended loop
    s := public.company_limit_status(r.id);
    if (s->>'over_limit')::boolean then
      company_id   := r.id;
      company_name := s->>'company_name';
      exceeded     := array_to_string(array(select jsonb_array_elements_text(s->'exceeded')), ',');
      usage        := s->'usage';
      limits       := s->'limits';
      return next;
    end if;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_company_archive(p_company_id uuid, p_archive boolean, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
  v_name   text;
begin
  perform public.require_admin_permission('companies.write');

  if p_archive and (p_reason is null or length(trim(p_reason)) = 0) then
    raise exception 'سبب الأرشفة مطلوب' using errcode = '22023';
  end if;

  select to_jsonb(c.*), c.name into v_before, v_name
    from public.companies c where c.id = p_company_id;
  if v_before is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  update public.companies
     set archived_at    = case when p_archive then now() else null end,
         archive_reason = case when p_archive then p_reason else null end,
         updated_at     = now()
   where id = p_company_id
  returning to_jsonb(companies.*) into v_after;

  perform public.admin_audit(
    p_action       => case when p_archive then 'company.archive' else 'company.unarchive' end,
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_name,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_company_assign_plan(p_company_id uuid, p_plan_row_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_plan    public.subscription_plans;
  v_before  jsonb;
  v_after   jsonb;
begin
  perform public.require_admin_permission('subscriptions.write');
  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  select * into v_plan from public.subscription_plans where id = p_plan_row_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  if not v_plan.is_active then
    raise exception 'plan_inactive' using errcode = '22023';
  end if;
  select jsonb_build_object(
           'plan_id', plan_id,
           'max_users', max_users,
           'max_branches', max_branches,
           'max_products', max_products,
           'max_invoices_month', max_invoices_month,
           'max_reps', max_reps,
           'max_devices', max_devices,
           'name', name)
    into v_before
    from public.companies where id = p_company_id;
  if v_before is null then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;
  update public.companies
     set plan_id            = v_plan.tier,
         max_users          = v_plan.max_users,
         max_branches       = v_plan.max_branches,
         max_products       = v_plan.max_products,
         max_invoices_month = v_plan.max_invoices_month,
         max_reps           = v_plan.max_reps,
         max_devices        = v_plan.max_devices,
         updated_at         = now()
   where id = p_company_id
  returning jsonb_build_object(
              'plan_id', plan_id,
              'max_users', max_users,
              'max_branches', max_branches,
              'max_products', max_products,
              'max_invoices_month', max_invoices_month,
              'max_reps', max_reps,
              'max_devices', max_devices,
              'name', name)
    into v_after;
  perform public.admin_audit(
    p_action       => 'company.plan_assigned',
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_after->>'name',
    p_reason       => btrim(p_reason),
    p_before       => v_before,
    p_after        => v_after,
    p_metadata     => jsonb_build_object(
      'plan_row_id', v_plan.id,
      'plan_label', v_plan.label,
      'plan_tier', v_plan.tier,
      'plan_price', v_plan.price,
      'plan_duration_days', v_plan.duration_days,
      'snapshot', true
    )
  );
  return jsonb_build_object(
    'ok', true,
    'plan_name', v_plan.name,
    'plan_label', v_plan.label,
    'limits', v_after
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_company_detail(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company jsonb;
  v_result  jsonb;
begin
  perform public.require_admin_permission('companies.read');

  select to_jsonb(c.*) into v_company from public.companies c where c.id = p_company_id;
  if v_company is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  select v_company || jsonb_build_object(
    'members_count',     (select count(*) from public.company_members m where m.company_id = p_company_id),
    'active_members',    (select count(*) from public.company_members m where m.company_id = p_company_id and m.is_active),
    'branches_count',    (select count(*) from public.branches b where b.company_id = p_company_id),
    'warehouses_count',  (select count(*) from public.warehouses w where w.company_id = p_company_id),
    'products_count',    (select count(*) from public.products pr where pr.company_id = p_company_id),
    'customers_count',   (select count(*) from public.customers cu where cu.company_id = p_company_id),
    'sales_count',       (select count(*) from public.sales s where s.company_id = p_company_id),
    'sales_last_30d',    (select count(*) from public.sales s where s.company_id = p_company_id and s.sale_date >= now() - interval '30 days'),
    'last_sale_at',      (select max(s.sale_date) from public.sales s where s.company_id = p_company_id),
    'purchases_count',   (select count(*) from public.purchases p where p.company_id = p_company_id),
    'reps_count',        (select count(*) from public.sales_reps r where r.company_id = p_company_id and r.is_active),
    'payments_total',    (select coalesce(sum(amount), 0) from public.subscription_payments sp where sp.company_id = p_company_id and sp.status = 'received'),
    'payments_count',    (select count(*) from public.subscription_payments sp where sp.company_id = p_company_id),
    'tickets_count',     (select count(*) from public.support_tickets t where t.company_id = p_company_id),
    'open_tickets',      (select count(*) from public.support_tickets t where t.company_id = p_company_id and coalesce(t.status, 'open') not in ('closed', 'resolved')),
    'support_grants',    (select coalesce(jsonb_agg(to_jsonb(g) order by g.granted_at desc), '[]'::jsonb)
                            from public.company_support_grants g
                           where g.company_id = p_company_id),
    'recent_audit',      (select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at desc), '[]'::jsonb)
                            from (select id, created_at, actor_email, action, entity_label, reason
                                    from public.audit_logs
                                   where entity_id = p_company_id
                                   order by created_at desc
                                   limit 20) a)
  ) into v_result;

  return v_result;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_company_payments(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  perform public.require_admin_permission('subscriptions.read');

  select coalesce(jsonb_agg(row order by created_at desc), '[]'::jsonb)
    into v_result
    from (
      select jsonb_build_object(
               'id', sp.id,
               'amount', sp.amount,
               'status', sp.status,
               'payment_method', sp.payment_method,
               'gateway_id', sp.gateway_id,
               'gateway_mode', sp.gateway_mode,
               'gateway_ref', sp.gateway_ref,
               'checkout_url', sp.checkout_url,
               'notes', sp.notes,
               'receipt_no', sp.receipt_no,
               'period_start', sp.period_start,
               'period_end', sp.period_end,
               'plan_label', p.label,
               'created_at', sp.created_at,
               'verified_at', sp.verified_at,
               'applied_at', sp.applied_at
             ) as row,
             sp.created_at
        from public.subscription_payments sp
        left join public.subscription_plans p on p.id = sp.plan_id
       where sp.company_id = p_company_id
       order by sp.created_at desc
       limit 50
    ) x;

  return v_result;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_company_set_limits(p_company_id uuid, p_max_users integer DEFAULT NULL::integer, p_max_branches integer DEFAULT NULL::integer, p_reason text DEFAULT NULL::text, p_max_products integer DEFAULT NULL::integer, p_max_invoices_month integer DEFAULT NULL::integer, p_max_reps integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('companies.write');

  if p_max_users is not null and p_max_users < 1 then
    raise exception 'حد المستخدمين يجب أن يكون 1 أو أكثر' using errcode = '22023';
  end if;
  if p_max_branches is not null and p_max_branches < 1 then
    raise exception 'حد الفروع يجب أن يكون 1 أو أكثر' using errcode = '22023';
  end if;
  if (p_max_products is not null and p_max_products < 0)
     or (p_max_invoices_month is not null and p_max_invoices_month < 0)
     or (p_max_reps is not null and p_max_reps < 0) then
    raise exception 'الحدود لا تكون سالبة' using errcode = '22023';
  end if;

  select jsonb_build_object(
           'max_users', max_users, 'max_branches', max_branches,
           'max_products', max_products, 'max_invoices_month', max_invoices_month,
           'max_reps', max_reps, 'name', name)
    into v_before
    from public.companies where id = p_company_id;

  if v_before is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  update public.companies
     set max_users          = coalesce(p_max_users, max_users),
         max_branches       = coalesce(p_max_branches, max_branches),
         max_products       = coalesce(p_max_products, max_products),
         max_invoices_month = coalesce(p_max_invoices_month, max_invoices_month),
         max_reps           = coalesce(p_max_reps, max_reps),
         updated_at         = now()
   where id = p_company_id
  returning jsonb_build_object(
              'max_users', max_users, 'max_branches', max_branches,
              'max_products', max_products, 'max_invoices_month', max_invoices_month,
              'max_reps', max_reps, 'name', name)
    into v_after;

  perform public.admin_audit(
    p_action       => 'company.set_limits',
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_after->>'name',
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after,
    p_metadata     => null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_db_stats()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_result jsonb;
begin
  perform public.require_admin_permission('database.read');

  select jsonb_build_object(
    'db_size', pg_size_pretty(pg_database_size(current_database())),
    'db_size_bytes', pg_database_size(current_database()),
    'connections', (select count(*) from pg_stat_activity),
    'connections_active', (select count(*) from pg_stat_activity where state = 'active'),
    'max_connections', current_setting('max_connections')::int,
    'cache_hit_ratio', (
      select case when sum(blks_hit) + sum(blks_read) = 0 then null
                  else round(100.0 * sum(blks_hit) / (sum(blks_hit) + sum(blks_read)), 2) end
        from pg_stat_database where datname = current_database()
    ),
    'tables', (
      select coalesce(jsonb_agg(row_to_json(t) order by t.total_bytes desc), '[]'::jsonb)
        from (
          select c.relname as table_name,
                 pg_total_relation_size(c.oid) as total_bytes,
                 pg_size_pretty(pg_total_relation_size(c.oid)) as total_size,
                 coalesce(s.n_live_tup, 0) as live_rows,
                 coalesce(s.seq_scan, 0) as seq_scans,
                 coalesce(s.idx_scan, 0) as idx_scans
            from pg_class c
            join pg_namespace n on n.oid = c.relnamespace
            left join pg_stat_user_tables s on s.relid = c.oid
           where n.nspname = 'public' and c.relkind = 'r'
        ) t
    ),
    'slow_queries', (
      select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb)
        from (
          select left(query, 400) as query,
                 calls,
                 round(total_exec_time::numeric, 1) as total_ms,
                 round(mean_exec_time::numeric, 1) as mean_ms,
                 rows
            from extensions.pg_stat_statements
           where query not ilike '%pg_stat_statements%'
           order by mean_exec_time desc
           limit 15
        ) t
    )
  ) into v_result;

  return v_result;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_device_elevate(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid   uuid := auth.uid();
  v_sid   uuid;
  v_hash  text;
  v_dev   public.admin_trusted_devices;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if p_token is null or length(btrim(p_token)) < 32 then
    raise exception 'invalid_device_token' using errcode = '42501';
  end if;

  begin
    v_sid := nullif(current_setting('request.jwt.claims', true)::json ->> 'session_id', '')::uuid;
  exception when others then
    raise exception 'invalid_session' using errcode = '42501';
  end;
  if v_sid is null then
    raise exception 'invalid_session' using errcode = '42501';
  end if;

  v_hash := encode(sha256(convert_to(btrim(p_token), 'UTF8')), 'hex');

  select * into v_dev
    from public.admin_trusted_devices d
   where d.token_hash = v_hash
     and d.user_id = v_uid
     and d.revoked_at is null
     and d.expires_at > now();
  if not found then
    raise exception 'invalid_device_token' using errcode = '42501';
  end if;

  insert into public.admin_session_elevations (session_id, user_id, device_id, elevated_until)
  values (v_sid, v_uid, v_dev.id, v_dev.expires_at)
  on conflict (session_id) do update
    set user_id = excluded.user_id,
        device_id = excluded.device_id,
        elevated_until = excluded.elevated_until,
        last_seen_at = now();

  update public.admin_trusted_devices set last_used_at = now() where id = v_dev.id;

  return jsonb_build_object('ok', true, 'device_id', v_dev.id, 'elevated_until', v_dev.expires_at);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_devices_list(p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(device_id uuid, user_id uuid, email text, full_name text, device_key text, platform text, app text, app_version text, first_seen_at timestamp with time zone, last_seen_at timestamp with time zone, last_ip inet, is_blocked boolean, blocked_reason text, company_names text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('devices.read');

  return query
  select d.id, d.user_id, u.email::text, p.full_name,
         d.device_key, d.platform, d.app, d.app_version,
         d.first_seen_at, d.last_seen_at, d.last_ip,
         d.is_blocked, d.blocked_reason,
         (select string_agg(c.name, '، ')
            from public.company_members m
            join public.companies c on c.id = m.company_id
           where m.user_id = d.user_id)::text
    from public.user_devices d
    join auth.users u on u.id = d.user_id
    left join public.profiles p on p.user_id = d.user_id
   where p_search is null
      or length(trim(p_search)) = 0
      or u.email ilike '%' || p_search || '%'
      or p.full_name ilike '%' || p_search || '%'
      or d.device_key ilike '%' || p_search || '%'
   order by d.last_seen_at desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_error_groups(p_search text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(fingerprint text, severity text, kind text, message text, screen text, app text, company_id uuid, first_seen timestamp with time zone, last_seen timestamp with time zone, occurrences integer, status text, notes text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('errors.read');

  return query
  select g.fingerprint, g.severity, g.kind, g.message, g.screen, g.app, g.company_id,
         g.first_seen, g.last_seen, g.occurrences, g.status, g.notes
    from public.error_groups g
   where (p_status is null or p_status = '' or g.status = p_status)
     and (p_search is null or length(trim(p_search)) = 0
          or g.message ilike '%' || p_search || '%'
          or g.screen ilike '%' || p_search || '%'
          or g.fingerprint ilike '%' || p_search || '%')
   order by g.last_seen desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_error_samples(p_fingerprint text, p_limit integer DEFAULT 50)
 RETURNS TABLE(id uuid, occurred_at timestamp with time zone, app_version text, platform text, user_id uuid, company_id uuid, stack text, context jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('errors.read');

  return query
  select s.id, s.occurred_at, s.app_version, s.platform, s.user_id, s.company_id, s.stack, s.context
    from public.error_samples s
   where s.fingerprint = p_fingerprint
   order by s.occurred_at desc
   limit greatest(1, least(coalesce(p_limit, 50), 200));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_error_update(p_fingerprint text, p_status text, p_notes text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('errors.write');

  if p_status not in ('open', 'resolved', 'ignored') then
    raise exception 'حالة غير معروفة: %', p_status using errcode = '22023';
  end if;

  select to_jsonb(g.*) into v_before from public.error_groups g where g.fingerprint = p_fingerprint;
  if v_before is null then
    raise exception 'error group not found' using errcode = 'P0002';
  end if;

  update public.error_groups
     set status      = p_status,
         notes       = coalesce(p_notes, notes),
         resolved_by = case when p_status = 'resolved' then auth.uid() else null end,
         resolved_at = case when p_status = 'resolved' then now() else null end
   where fingerprint = p_fingerprint
  returning to_jsonb(error_groups.*) into v_after;

  perform public.admin_audit(
    p_action       => 'error.update_status',
    p_entity_type  => 'error_group',
    p_entity_id    => null,
    p_entity_label => p_fingerprint,
    p_reason       => p_notes,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_gateway_save(p_gateway_id text, p_mode text, p_is_enabled boolean, p_public_config jsonb, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
  v_label  text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;

  select label into v_label from public.payment_gateways where id = p_gateway_id;
  if v_label is null then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  select to_jsonb(c) into v_before
    from public.payment_gateway_configs c
   where c.gateway_id = p_gateway_id and c.mode = p_mode;

  insert into public.payment_gateway_configs as cfg (
    gateway_id, mode, is_enabled, public_config, updated_by, updated_at
  ) values (
    p_gateway_id, p_mode, coalesce(p_is_enabled, false),
    coalesce(p_public_config, '{}'::jsonb), auth.uid(), now()
  )
  on conflict (gateway_id, mode) do update
    set is_enabled    = excluded.is_enabled,
        public_config = excluded.public_config,
        updated_by    = excluded.updated_by,
        updated_at    = now()
  returning to_jsonb(cfg) into v_after;

  perform public.admin_audit(
    'gateway.save', 'payment_gateway', null,
    v_label || ' — ' || case p_mode when 'test' then 'اختبار' else 'إنتاج' end,
    p_reason, v_before, v_after, jsonb_build_object('gateway_id', p_gateway_id, 'mode', p_mode)
  );

  return v_after;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_gateway_secret_clear(p_gateway_id text, p_mode text, p_secret_name text, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_label text;
  v_hint  text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;

  select label into v_label from public.payment_gateways where id = p_gateway_id;
  if v_label is null then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  select right(secret_value, 4) into v_hint
    from public.payment_gateway_secrets
   where gateway_id = p_gateway_id and mode = p_mode and secret_name = p_secret_name;
  if v_hint is null then
    raise exception 'secret_not_found' using errcode = 'P0002';
  end if;

  delete from public.payment_gateway_secrets
   where gateway_id = p_gateway_id and mode = p_mode and secret_name = p_secret_name;

  perform public.admin_audit(
    'gateway.secret_clear', 'payment_gateway', null,
    v_label || ' — ' || case p_mode when 'test' then 'اختبار' else 'إنتاج' end || ' — ' || p_secret_name,
    p_reason,
    jsonb_build_object('secret_hint', v_hint),
    null,
    jsonb_build_object('gateway_id', p_gateway_id, 'mode', p_mode, 'secret_name', p_secret_name)
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_gateway_secret_set(p_gateway_id text, p_mode text, p_secret_name text, p_secret_value text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_fields jsonb;
  v_allowed boolean := false;
  v_label  text;
  v_old_hint text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;
  if p_secret_value is null or length(btrim(p_secret_value)) < 8 then
    raise exception 'secret_too_short' using errcode = '22023';
  end if;
  if p_secret_value ~ '\s' then
    raise exception 'secret_contains_whitespace' using errcode = '22023';
  end if;

  select label, fields into v_label, v_fields
    from public.payment_gateways where id = p_gateway_id;
  if v_label is null then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  select exists (
    select 1
      from jsonb_array_elements(coalesce(v_fields, '[]'::jsonb)) f
     where f ->> 'key' = p_secret_name
       and coalesce((f ->> 'secret')::boolean, false)
  ) into v_allowed;
  if not v_allowed then
    raise exception 'unknown_secret_field' using errcode = '22023';
  end if;

  -- الصف الأب لازم يكون موجود عشان المفتاح الأجنبي المركّب
  insert into public.payment_gateway_configs (gateway_id, mode)
  values (p_gateway_id, p_mode)
  on conflict (gateway_id, mode) do nothing;

  select right(secret_value, 4) into v_old_hint
    from public.payment_gateway_secrets
   where gateway_id = p_gateway_id and mode = p_mode and secret_name = p_secret_name;

  insert into public.payment_gateway_secrets as s (
    gateway_id, mode, secret_name, secret_value, updated_by, updated_at
  ) values (
    p_gateway_id, p_mode, p_secret_name, btrim(p_secret_value), auth.uid(), now()
  )
  on conflict (gateway_id, mode, secret_name) do update
    set secret_value = excluded.secret_value,
        updated_by   = excluded.updated_by,
        updated_at   = now();

  perform public.admin_audit(
    'gateway.secret_set', 'payment_gateway', null,
    v_label || ' — ' || case p_mode when 'test' then 'اختبار' else 'إنتاج' end || ' — ' || p_secret_name,
    p_reason,
    case when v_old_hint is null then null
         else jsonb_build_object('secret_hint', v_old_hint) end,
    jsonb_build_object('secret_hint', right(btrim(p_secret_value), 4)),
    jsonb_build_object('gateway_id', p_gateway_id, 'mode', p_mode, 'secret_name', p_secret_name)
  );

  return jsonb_build_object(
    'secret_name', p_secret_name,
    'hint', right(btrim(p_secret_value), 4),
    'updated_at', now()
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_gateway_test_poll(p_test_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_test    public.payment_gateway_tests;
  v_resp    net._http_response;
  v_ok      integer[] := array[200, 201];
  v_status  text;
  v_message text;
  v_label   text;
begin
  perform public.require_admin_permission('subscriptions.read');

  select * into v_test from public.payment_gateway_tests where id = p_test_id;
  if not found then
    raise exception 'test_not_found' using errcode = 'P0002';
  end if;

  if v_test.status <> 'running' then
    return to_jsonb(v_test);
  end if;

  select * into v_resp from net._http_response where id = v_test.request_id;
  if not found then
    return to_jsonb(v_test);
  end if;

  select coalesce(array_agg((x)::int), array[200]) into v_ok
    from jsonb_array_elements_text(
           (select probe -> 'ok_status' from public.payment_gateways where id = v_test.gateway_id)
         ) x;

  if v_resp.timed_out then
    v_status  := 'error';
    v_message := 'انتهت المهلة بدون رد من البوابة.';
  elsif v_resp.error_msg is not null then
    v_status  := 'error';
    v_message := left(v_resp.error_msg, 400);
  elsif v_resp.status_code = any (v_ok) then
    v_status  := 'ok';
    v_message := coalesce(
      (select probe ->> 'ok_message' from public.payment_gateways where id = v_test.gateway_id),
      'البوابة قبلت المفاتيح (HTTP ' || v_resp.status_code || ').'
    );
  elsif v_resp.status_code in (401, 403) then
    v_status  := 'fail';
    v_message := 'البوابة رفضت المفاتيح (HTTP ' || v_resp.status_code || '): ' || left(coalesce(v_resp.content, ''), 300);
  else
    v_status  := 'fail';
    v_message := 'رد غير متوقع (HTTP ' || v_resp.status_code || '): ' || left(coalesce(v_resp.content, ''), 300);
  end if;

  update public.payment_gateway_tests
     set status = v_status,
         http_status = v_resp.status_code,
         message = v_message,
         finished_at = now()
   where id = p_test_id
  returning * into v_test;

  update public.payment_gateway_configs
     set last_test_at = now(),
         last_test_ok = (v_status = 'ok'),
         last_test_message = v_message
   where gateway_id = v_test.gateway_id and mode = v_test.mode;

  select label into v_label from public.payment_gateways where id = v_test.gateway_id;

  perform public.admin_audit(
    'gateway.test', 'payment_gateway', null,
    coalesce(v_label, v_test.gateway_id) || ' — ' || case v_test.mode when 'test' then 'اختبار' else 'إنتاج' end,
    null, null, jsonb_build_object('status', v_status, 'http_status', v_resp.status_code),
    jsonb_build_object('gateway_id', v_test.gateway_id, 'mode', v_test.mode)
  );

  return to_jsonb(v_test);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_gateway_test_start(p_gateway_id text, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gw       public.payment_gateways;
  v_cfg      public.payment_gateway_configs;
  v_secrets  jsonb := '{}'::jsonb;
  v_missing  text[] := '{}'::text[];
  v_field    jsonb;
  v_url      text;
  v_method   text;
  v_headers  jsonb := '{}'::jsonb;
  v_body     jsonb := null;
  v_body_txt text;
  v_ok       integer[] := array[200, 201];
  v_req      bigint;
  v_test_id  uuid;
  v_key      text;
  v_val      text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;

  select * into v_gw from public.payment_gateways where id = p_gateway_id;
  if not found then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  if coalesce(v_gw.probe ->> 'kind', 'none') <> 'http' then
    raise exception 'probe_not_supported' using errcode = '22023';
  end if;

  select * into v_cfg from public.payment_gateway_configs
   where gateway_id = p_gateway_id and mode = p_mode;

  -- الأسرار المخزنة لهذه البيئة
  select coalesce(jsonb_object_agg(s.secret_name, s.secret_value), '{}'::jsonb)
    into v_secrets
    from public.payment_gateway_secrets s
   where s.gateway_id = p_gateway_id and s.mode = p_mode;

  -- الحقول المطلوبة: السرية من الجدول، والعامة من الإعداد
  for v_field in select * from jsonb_array_elements(coalesce(v_gw.fields, '[]'::jsonb)) loop
    if coalesce((v_field ->> 'required')::boolean, false) then
      v_key := v_field ->> 'key';
      if coalesce((v_field ->> 'secret')::boolean, false) then
        if coalesce(v_secrets ->> v_key, '') = '' then
          v_missing := v_missing || (v_field ->> 'label');
        end if;
      else
        if coalesce(v_cfg.public_config ->> v_key, '') = '' then
          v_missing := v_missing || (v_field ->> 'label');
        end if;
      end if;
    end if;
  end loop;

  if array_length(v_missing, 1) is not null then
    raise exception 'missing_fields: %', array_to_string(v_missing, '، ') using errcode = '22023';
  end if;

  v_url := v_gw.probe #>> array['url', p_mode];
  if coalesce(v_url, '') = '' then
    raise exception 'probe_not_available_in_mode' using errcode = '22023';
  end if;

  v_url := public.pg_apply_template(v_url, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets);
  v_method := upper(coalesce(v_gw.probe ->> 'method', 'POST'));

  for v_key, v_val in select key, value #>> '{}' from jsonb_each(coalesce(v_gw.probe -> 'headers', '{}'::jsonb)) loop
    v_headers := v_headers || jsonb_build_object(
      v_key, public.pg_apply_template(v_val, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets)
    );
  end loop;

  if v_gw.probe ? 'body' and jsonb_typeof(v_gw.probe -> 'body') = 'object' then
    v_body_txt := public.pg_apply_template(
      (v_gw.probe -> 'body')::text,
      coalesce(v_cfg.public_config, '{}'::jsonb),
      v_secrets
    );
    v_body := v_body_txt::jsonb;
  end if;

  if v_gw.probe ? 'ok_status' then
    select coalesce(array_agg((x)::int), array[200]) into v_ok
      from jsonb_array_elements_text(v_gw.probe -> 'ok_status') x;
  end if;

  if v_method = 'GET' then
    v_req := net.http_get(url := v_url, headers := v_headers, timeout_milliseconds := 15000);
  else
    v_req := net.http_post(
      url := v_url,
      body := coalesce(v_body, '{}'::jsonb),
      headers := case when v_headers = '{}'::jsonb
                      then '{"Content-Type":"application/json"}'::jsonb
                      else v_headers end,
      timeout_milliseconds := 15000
    );
  end if;

  insert into public.payment_gateway_tests (gateway_id, mode, request_id, status, started_by)
  values (p_gateway_id, p_mode, v_req, 'running', auth.uid())
  returning id into v_test_id;

  return jsonb_build_object(
    'test_id', v_test_id,
    'request_id', v_req,
    'ok_status', to_jsonb(v_ok),
    'url', v_url
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_gateways_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  perform public.require_admin_permission('subscriptions.read');

  select coalesce(jsonb_agg(g order by g_sort, g_id), '[]'::jsonb)
    into v_result
    from (
      select pg.id                              as g_id,
             pg.sort_order                      as g_sort,
             jsonb_build_object(
               'id', pg.id,
               'label', pg.label,
               'tagline', pg.tagline,
               'docs_url', pg.docs_url,
               'is_manual', pg.is_manual,
               'methods', pg.methods,
               'supports_recurring', pg.supports_recurring,
               'fields', pg.fields,
               'probe_notes', pg.probe ->> 'notes',
               'checkout_supported', (pg.checkout ? 'url'),
               'modes', jsonb_build_object(
                 'test', jsonb_build_object(
                   'is_enabled', coalesce(cfg_t.is_enabled, false),
                   'public_config', coalesce(cfg_t.public_config, '{}'::jsonb),
                   'last_test_at', cfg_t.last_test_at,
                   'last_test_ok', cfg_t.last_test_ok,
                   'last_test_message', cfg_t.last_test_message,
                   'secrets', coalesce(sec_t.list, '[]'::jsonb)
                 ),
                 'live', jsonb_build_object(
                   'is_enabled', coalesce(cfg_l.is_enabled, false),
                   'public_config', coalesce(cfg_l.public_config, '{}'::jsonb),
                   'last_test_at', cfg_l.last_test_at,
                   'last_test_ok', cfg_l.last_test_ok,
                   'last_test_message', cfg_l.last_test_message,
                   'secrets', coalesce(sec_l.list, '[]'::jsonb)
                 )
               )
             ) as g
        from public.payment_gateways pg
        left join public.payment_gateway_configs cfg_t
               on cfg_t.gateway_id = pg.id and cfg_t.mode = 'test'
        left join public.payment_gateway_configs cfg_l
               on cfg_l.gateway_id = pg.id and cfg_l.mode = 'live'
        left join (
          select s.gateway_id, s.mode,
                 jsonb_agg(jsonb_build_object(
                   'name', s.secret_name,
                   'hint', right(s.secret_value, 4),
                   'updated_at', s.updated_at
                 ) order by s.secret_name) as list
            from public.payment_gateway_secrets s
           where s.mode = 'test'
           group by s.gateway_id, s.mode
        ) sec_t on sec_t.gateway_id = pg.id
        left join (
          select s.gateway_id, s.mode,
                 jsonb_agg(jsonb_build_object(
                   'name', s.secret_name,
                   'hint', right(s.secret_value, 4),
                   'updated_at', s.updated_at
                 ) order by s.secret_name) as list
            from public.payment_gateway_secrets s
           where s.mode = 'live'
           group by s.gateway_id, s.mode
        ) sec_l on sec_l.gateway_id = pg.id
       where pg.is_active
    ) x;

  return v_result;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_get_rep_ledger_cash(p_company_id uuid, p_rep_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(id uuid, transaction_date timestamp with time zone, direction text, amount numeric, source_type text, reference text, notes text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_t uuid;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;
  
  -- إصلاح: استخدام sr.id بدلاً من id
  select sr.treasury_id into v_t from sales_reps sr where sr.id = p_rep_id and sr.company_id = p_company_id;
  
  if v_t is null then return; end if;
  
  return query 
    select ct.id, ct.transaction_date, ct.direction, ct.amount,
           ct.source_type, ct.reference, ct.notes
    from cash_transactions ct
    where ct.treasury_id = v_t
      and (p_from is null or ct.transaction_date >= p_from)
      and (p_to is null or ct.transaction_date <= p_to)
    order by ct.transaction_date desc;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_grant_rep_custody(p_company_id uuid, p_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_treasury_id    uuid;
  v_warehouse_id   uuid;
  v_cash_account_id uuid;
  v_rep_name       text;
  v_branch_id      uuid;
  v_treasury_name  text;
  v_warehouse_name text;
  v_gl_code        text;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  if not exists (
    select 1 from sales_reps
     where id = p_rep_id and company_id = p_company_id
  ) then
    raise exception 'sales_rep % not found for company %', p_rep_id, p_company_id;
  end if;

  select coalesce(nullif(btrim(p.full_name), ''), 'مندوب'), sr.branch_id
    into v_rep_name, v_branch_id
    from sales_reps sr
    left join profiles p on p.user_id = sr.user_id
   where sr.id = p_rep_id;

  v_treasury_name  := 'عهدة ' || v_rep_name;
  v_warehouse_name := 'مخزن عهدة ' || v_rep_name;

  -- كود GL بتاع حساب العهدة: نفس الموجود على الخزائن التلاتة، وبس لو الكود
  -- متاح في الشركة و نوعه صح (التريجر بيرفض غير كده).
  select case when exists (
           select 1 from gl_accounts
            where company_id = p_company_id
              and code = '1203'
              and kind = 'asset'
              and normal_side = 'debit'
         ) then '1203' else null end
    into v_gl_code;

  -- 1) الخزنة (أو اللي موجودة أصلًا)
  select t.id, t.cash_account_id
    into v_treasury_id, v_cash_account_id
    from treasuries t
   where t.company_id = p_company_id
     and t.kind = 'rep_custody'
     and t.sales_rep_id = p_rep_id;

  if v_cash_account_id is null then
    -- حساب نقدي باسم الخزنة، ولو موجود من محاولة سابقة بنعيد استخدامه.
    select id into v_cash_account_id
      from cash_accounts
     where company_id = p_company_id
       and name = v_treasury_name
       and type = 'cash'
     order by created_at
     limit 1;

    if v_cash_account_id is null then
      insert into cash_accounts (company_id, name, type, gl_code)
      values (p_company_id, v_treasury_name, 'cash', v_gl_code)
      returning id into v_cash_account_id;
    end if;
  end if;

  if v_treasury_id is null then
    insert into treasuries (company_id, name, kind, sales_rep_id, cash_account_id)
    values (p_company_id, v_treasury_name, 'rep_custody', p_rep_id, v_cash_account_id)
    returning id into v_treasury_id;
  elsif v_cash_account_id is not null then
    -- خزنة قديمة من غير حساب: نربطها بالحساب.
    update treasuries
       set cash_account_id = v_cash_account_id
     where id = v_treasury_id
       and cash_account_id is null;
  end if;

  -- 2) المخزن
  select id into v_warehouse_id
    from warehouses
   where company_id = p_company_id
     and kind = 'rep_custody'
     and sales_rep_id = p_rep_id;

  if v_warehouse_id is null then
    -- اسم المخزن عليه unique(company_id, name). لو الاسم محجوز لمندوب تاني
    -- (مندوب قديم/صف تاني) بنضيف لاحقة بدل ما نفشل بخطأ قيد خام.
    if exists (
      select 1 from warehouses
       where company_id = p_company_id and name = v_warehouse_name
    ) then
      v_warehouse_name := v_warehouse_name || ' (' || left(p_rep_id::text, 4) || ')';
    end if;

    insert into warehouses (company_id, name, kind, sales_rep_id, branch_id)
    values (p_company_id, v_warehouse_name, 'rep_custody', p_rep_id, v_branch_id)
    returning id into v_warehouse_id;
  end if;

  update sales_reps
     set rep_type = 'custody',
         treasury_id = v_treasury_id,
         warehouse_id = v_warehouse_id
   where id = p_rep_id
     and company_id = p_company_id;

  return jsonb_build_object(
    'sales_rep_id', p_rep_id,
    'treasury_id', v_treasury_id,
    'cash_account_id', v_cash_account_id,
    'warehouse_id', v_warehouse_id
  );
end
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_has_permission(p_permission text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select exists (
    select 1
      from public.admin_staff s
      join public.admin_role_permissions rp on rp.role_id = s.role_id
     where s.user_id = auth.uid()
       and s.is_active
       and rp.permission_key = p_permission
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_list_rep_candidates(p_company_id uuid)
 RETURNS TABLE(user_id uuid, full_name text, email text, role text, is_already_rep boolean, sales_rep_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- التحقق من صلاحية المستخدم
  if public.has_company_role(p_company_id, array['owner','manager','admin']) is not true then
    raise exception 'PERMISSION_DENIED';
  end if;

  return query
  select
    cm.user_id,
    -- جلب الاسم من بيانات المستخدم أو البريد الإلكتروني
    coalesce(u.raw_user_meta_data->>'full_name', u.email, 'بدون اسم')::text as full_name,
    u.email::text,
    cm.role::text,
    (sr.id is not null)::boolean as is_already_rep,
    sr.id as sales_rep_id
  from public.company_members cm
  -- الربط بجدول المستخدمين الأساسي لضمان وجود id و email
  left join auth.users u on u.id = cm.user_id
  left join public.sales_reps sr on sr.company_id = cm.company_id and sr.user_id = cm.user_id
  where cm.company_id = p_company_id and cm.is_active = true
  order by sr.id nulls first, u.email;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_list_rep_custody(p_company_id uuid)
 RETURNS TABLE(sales_rep_id uuid, user_id uuid, full_name text, rep_type text, treasury_id uuid, warehouse_id uuid, is_provisioned boolean, cash_balance numeric, total_stock_qty numeric, distinct_products integer, cash_last_movement timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select sr.id,
           sr.user_id,
           coalesce(p.full_name, 'بدون اسم'),
           sr.rep_type,
           sr.treasury_id,
           sr.warehouse_id,
           (sr.treasury_id is not null and sr.warehouse_id is not null),
           coalesce(s.cash_balance, 0)::numeric(14,2),
           coalesce(s.total_stock_qty, 0)::numeric(14,3),
           coalesce(s.distinct_products, 0)::int,
           s.cash_last_movement
    from public.sales_reps sr
    left join public.profiles p on p.user_id = sr.user_id
    left join public.rep_custody_summary s on s.sales_rep_id = sr.id
    where sr.company_id = p_company_id and sr.is_active = true
    order by p.full_name nulls last, sr.id;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_list_stock_requests(p_company_id uuid)
 RETURNS TABLE(id uuid, sales_rep_id uuid, rep_name text, items jsonb, status text, admin_notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select r.id, r.sales_rep_id, coalesce(p.full_name, 'Rep'),
      (select jsonb_agg(jsonb_build_object(
          'product_id', pr.id, 'product_name', pr.name,
          'quantity', (i->>'quantity')::numeric))
       from jsonb_array_elements(r.items) i
       join public.products pr on pr.id = (i->>'product_id')::uuid) as items_list,
      r.status, r.admin_notes, r.created_at
    from public.custody_stock_requests r
    left join public.sales_reps sr on sr.id = r.sales_rep_id
    left join public.profiles p on p.user_id = sr.user_id
    where r.company_id = p_company_id
    order by r.created_at desc;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_list_treasuries(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, kind text, branch_id uuid, sales_rep_id uuid, cash_account_id uuid, is_active boolean, balance numeric, movements_count bigint, last_movement_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_permission(p_company_id, 'cash.view') then
    raise exception 'Permission denied: cash.view';
  end if;
  return query
    select t.id, t.name, t.kind, t.branch_id, t.sales_rep_id,
           t.cash_account_id, t.is_active,
           coalesce(tb.balance,0), coalesce(tb.movements_count,0), tb.last_movement_at
    from treasuries t
    left join treasury_balances tb on tb.treasury_id = t.id
    where t.company_id = p_company_id
    order by t.kind, t.name;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_list_warehouse_stock(p_company_id uuid, p_warehouse_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, unit_id uuid, unit_name text, quantity_on_hand numeric, branch_quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_kind text;
  v_branch_id uuid;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  select kind, branch_id into v_kind, v_branch_id
  from warehouses where id = p_warehouse_id and company_id = p_company_id;

  return query
    select p.id,
           p.name,
           p.sku,
           p.default_unit_id,
           u.name,
           coalesce(wb.quantity_on_hand, 0)::numeric as quantity_on_hand,
           case
             when v_branch_id is null then null
             else coalesce((
               select sum(ib.quantity_on_hand)
               from inventory_balances ib
               where ib.branch_id = v_branch_id
                 and ib.company_id = p_company_id
                 and ib.product_id = p.id
             ), 0)::numeric
           end as branch_quantity_on_hand
    from products p
    left join units u on u.id = p.default_unit_id
    left join warehouse_balances wb
      on wb.warehouse_id = p_warehouse_id
     and wb.company_id = p_company_id
     and wb.product_id = p.id
    where p.company_id = p_company_id
      and coalesce(wb.quantity_on_hand, 0) <> 0
    order by p.name;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_list_warehouses(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, kind text, branch_id uuid, sales_rep_id uuid, is_active boolean, distinct_products integer, total_qty numeric, last_movement_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select w.id, w.name, w.kind, w.branch_id, w.sales_rep_id, w.is_active,
           coalesce((select count(*)::int from warehouse_balances wb where wb.warehouse_id=w.id),0),
           coalesce((select sum(wb.quantity_on_hand) from warehouse_balances wb where wb.warehouse_id=w.id),0),
           (select max(wb.last_movement_at) from warehouse_balances wb where wb.warehouse_id=w.id)
    from warehouses w
    where w.company_id = p_company_id
    order by w.kind, w.name;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_login_events(p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, created_at timestamp with time zone, email text, success boolean, reason text, ip inet, user_agent text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('security.read');

  return query
  select e.id, e.created_at, e.email, e.success, e.reason, e.ip, e.user_agent
    from public.login_events e
   where p_search is null
      or length(trim(p_search)) = 0
      or e.email ilike '%' || p_search || '%'
   order by e.created_at desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_clear_unverified()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid     uuid := auth.uid();
  v_removed integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.admin_staff s where s.user_id = v_uid and s.is_active
  ) then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  delete from auth.mfa_factors
   where user_id = v_uid and status <> 'verified';
  get diagnostics v_removed = row_count;

  if v_removed > 0 then
    perform public.admin_audit(
      'mfa.unverified_factors_cleared', 'admin_user', v_uid, null,
      'مسح عوامل مصادقة غير مكتملة من شاشة الأمان',
      jsonb_build_object('unverified', v_removed), jsonb_build_object('unverified', 0), null
    );
  end if;

  return v_removed;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_exempt()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select coalesce(
    (
      select true
        from public.platform_settings s,
             jsonb_array_elements_text(coalesce(s.value, '[]'::jsonb)) e(email)
        join auth.users u on lower(u.email) = lower(btrim(e.email))
       where s.key = 'security.mfa_exempt_emails'
         and u.id = auth.uid()
       limit 1
    ),
    false
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_factors()
 RETURNS TABLE(id uuid, friendly_name text, status text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.admin_staff s where s.user_id = v_uid and s.is_active
  ) then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  return query
  select f.id, f.friendly_name, f.status::text, f.created_at
    from auth.mfa_factors f
   where f.user_id = v_uid
   order by f.created_at;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor uuid := auth.uid();
begin
  perform public.require_admin_permission('team.read');

  return jsonb_build_object(
    'enforced', public.admin_mfa_required(),
    'my_aal', public.admin_aal(),
    'my_factors', (
      select count(*) from auth.mfa_factors f
       where f.user_id = v_actor and f.status = 'verified'
    ),
    'admins_without_mfa', (
      select coalesce(jsonb_agg(u.email order by u.email), '[]'::jsonb)
        from public.admin_staff s
        join auth.users u on u.id = s.user_id
       where s.is_active
         and not exists (
           select 1 from auth.mfa_factors f
            where f.user_id = s.user_id and f.status = 'verified'
         )
    )
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_recovery_generate()
 RETURNS text[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_uid   uuid := auth.uid();
  v_codes text[] := '{}';
  v_code  text;
  i       int;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.admin_staff s
     where s.user_id = v_uid and s.is_active
  ) then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  perform public.require_admin_permission('security.write');

  if public.admin_aal() <> 'aal2' then
    raise exception 'mfa_required' using errcode = '42501';
  end if;
  if not exists (
    select 1 from auth.mfa_factors f
     where f.user_id = v_uid and f.status = 'verified'
  ) then
    raise exception 'no_verified_factor' using errcode = '42501';
  end if;

  delete from public.admin_mfa_recovery_codes
   where user_id = v_uid and used_at is null;

  for i in 1..8 loop
    v_code := upper(substr(encode(gen_random_bytes(5), 'hex'), 1, 4)
             || '-' || substr(encode(gen_random_bytes(5), 'hex'), 1, 4));
    insert into public.admin_mfa_recovery_codes (user_id, code_hash)
    values (v_uid, encode(sha256(convert_to(v_code, 'UTF8')), 'hex'));
    v_codes := v_codes || v_code;
  end loop;

  perform public.admin_audit(
    'mfa.recovery_codes_generated', 'admin_user', v_uid, null,
    'توليد كودات استرجاع للمصادقة الثنائية',
    null, jsonb_build_object('count', 8), null
  );

  return v_codes;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_recovery_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  return jsonb_build_object(
    'remaining', (
      select count(*) from public.admin_mfa_recovery_codes c
       where c.user_id = v_uid and c.used_at is null
    ),
    'generated_at', (
      select max(c.created_at) from public.admin_mfa_recovery_codes c
       where c.user_id = v_uid and c.used_at is null
    ),
    'factors', (
      select count(*) from auth.mfa_factors f
       where f.user_id = v_uid and f.status = 'verified'
    ),
    'aal', public.admin_aal()
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_recovery_use(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid      uuid := auth.uid();
  v_hash     text;
  v_code_id  uuid;
  v_removed  int;
  v_attempts int;
  v_window   timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.admin_staff s
     where s.user_id = v_uid and s.is_active
  ) then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  select a.attempts, a.window_start into v_attempts, v_window
    from public.admin_mfa_recovery_attempts a
   where a.user_id = v_uid;

  if v_window is null or v_window < now() - interval '15 minutes' then
    v_attempts := 0;
  end if;
  if v_attempts >= 5 then
    raise exception 'too_many_attempts' using errcode = '42501';
  end if;

  v_hash := encode(sha256(convert_to(upper(btrim(coalesce(p_code, ''))), 'UTF8')), 'hex');

  select c.id into v_code_id
    from public.admin_mfa_recovery_codes c
   where c.user_id = v_uid and c.code_hash = v_hash and c.used_at is null
   limit 1;

  if v_code_id is null then
    insert into public.admin_mfa_recovery_attempts (user_id, attempts, window_start)
    values (v_uid, 1, now())
    on conflict (user_id) do update
      set attempts = case
            when public.admin_mfa_recovery_attempts.window_start < now() - interval '15 minutes' then 1
            else public.admin_mfa_recovery_attempts.attempts + 1 end,
          window_start = case
            when public.admin_mfa_recovery_attempts.window_start < now() - interval '15 minutes' then now()
            else public.admin_mfa_recovery_attempts.window_start end;

    perform public.admin_audit(
      'mfa.recovery_failed', 'admin_user', v_uid, null,
      'محاولة استخدام كود استرجاع غير صحيح', null, null, null
    );
    raise exception 'invalid_code' using errcode = '42501';
  end if;

  update public.admin_mfa_recovery_codes set used_at = now() where id = v_code_id;

  delete from public.admin_mfa_recovery_attempts where user_id = v_uid;

  delete from auth.mfa_factors where user_id = v_uid;
  get diagnostics v_removed = row_count;

  perform public.admin_audit(
    'mfa.factors_reset_with_recovery_code', 'admin_user', v_uid, null,
    'إعادة تعيين المصادقة الثنائية بكود استرجاع',
    jsonb_build_object('factors', v_removed), jsonb_build_object('factors', 0), null
  );

  return jsonb_build_object('ok', true, 'factors_removed', v_removed);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_required()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select coalesce(
    (select (value #>> '{}')::boolean from public.platform_settings
      where key = 'security.require_mfa_for_admins'),
    false
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_mfa_state()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_state jsonb;
begin
  v_state := jsonb_build_object(
    'enforced', public.admin_mfa_required(),
    'exempt', public.admin_mfa_exempt(),
    'aal', public.admin_aal()
  );

  if public.is_platform_admin() then
    v_state := v_state || jsonb_build_object(
      'exempt_emails',
      coalesce(
        (select value
           from public.platform_settings
          where key = 'security.mfa_exempt_emails'),
        '[]'::jsonb
      )
    );
  end if;

  return v_state;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_notification_mark_all_read()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count integer;
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  insert into public.admin_notification_reads (notification_id, user_id)
  select n.id, auth.uid()
    from public.admin_notifications n
   where not exists (
     select 1 from public.admin_notification_reads r
      where r.notification_id = n.id and r.user_id = auth.uid()
   )
  on conflict (notification_id, user_id) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_notification_mark_read(p_ids uuid[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count integer;
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  insert into public.admin_notification_reads (notification_id, user_id)
  select x, auth.uid() from unnest(coalesce(p_ids, '{}'::uuid[])) as x
  on conflict (notification_id, user_id) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_notification_telegram()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_token text;
  v_chat  text;
  v_text  text;
begin
  select btrim(decrypted_secret, E' \t\r\n') into v_token
    from vault.decrypted_secrets where name = 'telegram_bot_token';
  select btrim(decrypted_secret, E' \t\r\n') into v_chat
    from vault.decrypted_secrets where name = 'telegram_chat_id';

  if coalesce(v_token, '') = '' or coalesce(v_chat, '') = '' then
    insert into public.admin_notification_deliveries (notification_id, channel, status, error)
    values (new.id, 'telegram', 'skipped', 'telegram_not_configured');
    return new;
  end if;

  v_text := new.title || E'\n' || new.message || E'\n'
         || to_char(new.created_at at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI');

  begin
    perform net.http_post(
      url  := 'https://api.telegram.org/bot' || v_token || '/sendMessage',
      body := jsonb_build_object(
                'chat_id', v_chat,
                'text', v_text,
                'disable_web_page_preview', true
              ),
      headers := jsonb_build_object('Content-Type', 'application/json'),
      timeout_milliseconds := 5000
    );

    insert into public.admin_notification_deliveries (notification_id, channel, status)
    values (new.id, 'telegram', 'queued');
  exception when others then
    insert into public.admin_notification_deliveries (notification_id, channel, status, error)
    values (new.id, 'telegram', 'failed',
            left(regexp_replace(coalesce(sqlerrm, 'unknown'),
                                '[0-9]{8,}:[A-Za-z0-9_-]{30,}', '[redacted]', 'g'), 200));
  end;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_overview()
 RETURNS TABLE(companies_total integer, companies_active integer, companies_trial integer, companies_suspended integer, companies_lifetime integer, companies_new_today integer, companies_new_this_month integer, companies_new_this_year integer, companies_active_last_7d integer, users_total integer, branches_total integer, sales_total bigint, sales_today bigint, sales_this_month bigint, products_total bigint, customers_total bigint, revenue_total numeric, revenue_this_month numeric, computed_at timestamp with time zone, recent_companies jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_now timestamptz := now();
  v_today_start timestamptz := date_trunc('day', v_now at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
  v_month_start timestamptz := date_trunc('month', v_now at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
  v_year_start  timestamptz := date_trunc('year',  v_now at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
  v_can_see_money boolean := public.admin_has_permission('revenue.read');
begin
  perform public.require_admin_permission('companies.read');

  return query
  select
    (select count(*)::int from public.companies),
    (select count(*)::int from public.companies where subscription_status = 'active' and not is_suspended and not is_lifetime),
    (select count(*)::int from public.companies where subscription_status = 'trial' and not is_suspended),
    (select count(*)::int from public.companies where is_suspended),
    (select count(*)::int from public.companies where is_lifetime and not is_suspended),
    (select count(*)::int from public.companies where created_at >= v_today_start),
    (select count(*)::int from public.companies where created_at >= v_month_start),
    (select count(*)::int from public.companies where created_at >= v_year_start),
    (select count(*)::int from public.companies where updated_at >= v_now - interval '7 days'),
    (select count(*)::int from public.profiles),
    (select count(*)::int from public.branches),
    (select count(*)::bigint from public.sales where status is distinct from 'voided'),
    (select count(*)::bigint from public.sales where status is distinct from 'voided' and sale_date >= v_today_start),
    (select count(*)::bigint from public.sales where status is distinct from 'voided' and sale_date >= v_month_start),
    (select count(*)::bigint from public.products),
    (select count(*)::bigint from public.customers),
    case when v_can_see_money
      then (select coalesce(sum(amount), 0) from public.subscription_payments where status = 'received')
      else null end,
    case when v_can_see_money
      then (select coalesce(sum(amount), 0) from public.subscription_payments where status = 'received' and created_at >= v_month_start)
      else null end,
    v_now,
    (select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc), '[]'::jsonb)
       from (select id, name, subscription_status, is_suspended, is_lifetime, created_at
               from public.companies order by created_at desc limit 5) t);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_payment_apply(p_payment_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('subscriptions.write');
  return public.subscription_apply_core(p_payment_id, 'admin', p_reason);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_payment_attempt_create(p_company_id uuid, p_plan_row_id uuid, p_gateway_id text, p_mode text DEFAULT 'test'::text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_plan        public.subscription_plans;
  v_company     public.companies;
  v_gateway     public.payment_gateways;
  v_cfg         public.payment_gateway_configs;
  v_start       date;
  v_end         date;
  v_amount      numeric;
  v_payment_id  uuid;
  v_receipt     text;
  v_label       text;
  v_notes       text;
  v_method      text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;

  select * into v_company from public.companies where id = p_company_id;
  if not found then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;

  select * into v_plan from public.subscription_plans where id = p_plan_row_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  if not v_plan.is_active then
    raise exception 'plan_inactive' using errcode = '22023';
  end if;

  select * into v_gateway from public.payment_gateways where id = p_gateway_id;
  if not found then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  if not v_gateway.is_manual then
    select * into v_cfg from public.payment_gateway_configs
     where gateway_id = p_gateway_id and mode = p_mode;
    if not found or not coalesce(v_cfg.is_enabled, false) then
      raise exception 'gateway_disabled' using errcode = '22023';
    end if;
  end if;

  v_amount := coalesce(v_plan.price, 0);
  if v_amount < 0 then
    raise exception 'amount_negative' using errcode = '22023';
  end if;

  -- التجديد يبدأ من انتهاء الاشتراك الحالي لو لسه ساري، وإلا من النهارده
  v_start := greatest(current_date, coalesce(v_company.subscribed_until::date, current_date));
  v_end   := case
               when v_plan.billing_cycle = 'lifetime' or v_plan.duration_days is null then null
               else v_start + v_plan.duration_days
             end;

  v_receipt := 'SUB-' || to_char(now(), 'YYYYMMDD') || '-'
               || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  v_method := case when v_gateway.is_manual then 'instapay' else v_gateway.id end;

  v_label := v_plan.label;
  v_notes := 'تجديد — ' || v_label || ' — '
             || case when v_end is null then 'مدى الحياة'
                     else 'من ' || to_char(v_start, 'YYYY-MM-DD')
                          || ' إلى ' || to_char(v_end, 'YYYY-MM-DD') end;

  insert into public.subscription_payments (
    company_id, amount, payment_method, notes, created_by, status,
    plan_id, period_start, period_end, receipt_no,
    gateway_id, gateway_mode
  ) values (
    p_company_id, v_amount, v_method, v_notes, auth.uid(), 'pending',
    v_plan.id, v_start, v_end, v_receipt,
    v_gateway.id, case when v_gateway.is_manual then null else p_mode end
  )
  returning id into v_payment_id;

  perform public.admin_audit(
    'payment.attempt_create', 'subscription_payment', v_payment_id,
    v_company.name || ' — ' || v_label,
    p_reason, null,
    jsonb_build_object(
      'amount', v_amount, 'plan', v_plan.name, 'gateway', v_gateway.id,
      'mode', p_mode, 'period_start', v_start, 'period_end', v_end,
      'receipt_no', v_receipt, 'status', 'pending'
    ),
    jsonb_build_object('company_id', p_company_id, 'plan_row_id', p_plan_row_id)
  );

  return jsonb_build_object(
    'payment_id', v_payment_id,
    'receipt_no', v_receipt,
    'amount', v_amount,
    'status', 'pending',
    'gateway_id', v_gateway.id,
    'gateway_mode', case when v_gateway.is_manual then null else p_mode end,
    'is_manual', v_gateway.is_manual,
    'period_start', v_start,
    'period_end', v_end,
    'plan_label', v_label,
    'notes', v_notes
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_payment_checkout_poll(p_payment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pay     public.subscription_payments;
  v_gateway public.payment_gateways;
  v_req     bigint;
  v_resp    net._http_response;
  v_content jsonb;
  v_path    text;
  v_value   text;
  v_url     text;
  v_ok      integer[] := array[200, 201];
  v_ref     text;
begin
  perform public.require_admin_permission('subscriptions.read');

  select * into v_pay from public.subscription_payments where id = p_payment_id;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.checkout_started_at is null then
    raise exception 'checkout_not_started' using errcode = '22023';
  end if;
  if v_pay.checkout_url is not null then
    return jsonb_build_object('payment_id', p_payment_id, 'checkout_url', v_pay.checkout_url, 'status', 'ready');
  end if;

  select * into v_gateway from public.payment_gateways where id = v_pay.gateway_id;

  v_req := nullif(split_part(coalesce(v_pay.gateway_ref, ''), ':', 2), '')::bigint;
  if v_req is null then
    raise exception 'checkout_request_unknown' using errcode = '22023';
  end if;

  select * into v_resp from net._http_response where id = v_req;
  if not found then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'pending',
                              'message', 'البوابة لم ترد بعد.');
  end if;

  if v_gateway.checkout ? 'ok_status' then
    select coalesce(array_agg((x)::int), v_ok) into v_ok
      from jsonb_array_elements_text(v_gateway.checkout -> 'ok_status') x;
  end if;

  if v_resp.timed_out or v_resp.error_msg is not null then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'error',
                              'message', coalesce(v_resp.error_msg, 'انتهت المهلة.'));
  end if;

  if not (v_resp.status_code = any (v_ok)) then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'error',
                              'http_status', v_resp.status_code,
                              'message', left(coalesce(v_resp.content, ''), 400));
  end if;

  begin
    v_content := coalesce(v_resp.content, '{}')::jsonb;
  exception when others then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'error',
                              'message', 'رد غير مفهوم من البوابة.');
  end;

  v_path := v_gateway.checkout ->> 'url_path';
  v_value := v_content #>> string_to_array(v_path, '.');

  if coalesce(v_value, '') = '' then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'error',
                              'message', 'البوابة لم ترجع رابط دفع.');
  end if;

  if v_gateway.checkout ? 'follow_up' then
    v_url := replace(v_gateway.checkout #>> array['follow_up', 'url'], '{{value}}', v_value);
    v_url := public.pg_apply_template(
      v_url,
      coalesce((select public_config from public.payment_gateway_configs
                 where gateway_id = v_pay.gateway_id and mode = v_pay.gateway_mode), '{}'::jsonb),
      (select coalesce(jsonb_object_agg(s.secret_name, s.secret_value), '{}'::jsonb)
         from public.payment_gateway_secrets s
        where s.gateway_id = v_pay.gateway_id and s.mode = v_pay.gateway_mode)
    );
  else
    v_url := v_value;
  end if;

  v_ref := coalesce(v_content ->> 'order', v_content ->> 'id', v_pay.receipt_no);

  update public.subscription_payments
     set checkout_url = v_url,
         gateway_ref = v_ref,
         checkout_expires_at = now() + interval '24 hours'
   where id = p_payment_id;

  perform public.admin_audit(
    'payment.checkout_ready', 'subscription_payment', p_payment_id,
    v_pay.receipt_no, null, null,
    jsonb_build_object('gateway_ref', v_ref), jsonb_build_object('gateway_id', v_pay.gateway_id)
  );

  return jsonb_build_object('payment_id', p_payment_id, 'status', 'ready',
                            'checkout_url', v_url, 'gateway_ref', v_ref);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_payment_checkout_start(p_payment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pay      public.subscription_payments;
  v_gateway  public.payment_gateways;
  v_cfg      public.payment_gateway_configs;
  v_secrets  jsonb := '{}'::jsonb;
  v_url      text;
  v_headers  jsonb := '{}'::jsonb;
  v_body_txt text;
  v_key      text;
  v_val      text;
  v_req      bigint;
  v_amount   text;
begin
  perform public.require_admin_permission('subscriptions.write');

  select * into v_pay from public.subscription_payments where id = p_payment_id;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.status <> 'pending' then
    raise exception 'payment_not_pending' using errcode = '22023';
  end if;
  if v_pay.gateway_id is null or v_pay.gateway_mode is null then
    raise exception 'payment_has_no_gateway' using errcode = '22023';
  end if;

  select * into v_gateway from public.payment_gateways where id = v_pay.gateway_id;
  if not found or not (v_gateway.checkout ? 'url') then
    raise exception 'checkout_not_supported' using errcode = '22023';
  end if;

  select * into v_cfg from public.payment_gateway_configs
   where gateway_id = v_pay.gateway_id and mode = v_pay.gateway_mode;
  if not found or not coalesce(v_cfg.is_enabled, false) then
    raise exception 'gateway_disabled' using errcode = '22023';
  end if;

  v_url := v_gateway.checkout #>> array['url', v_pay.gateway_mode];
  if coalesce(v_url, '') = '' then
    raise exception 'checkout_not_available_in_mode' using errcode = '22023';
  end if;

  select coalesce(jsonb_object_agg(s.secret_name, s.secret_value), '{}'::jsonb)
    into v_secrets
    from public.payment_gateway_secrets s
   where s.gateway_id = v_pay.gateway_id and s.mode = v_pay.gateway_mode;

  v_amount := to_char(coalesce(v_pay.amount, 0), 'FM9999999990.00');

  -- استبدال قيم الدفعة فوق قالب البوابة
  v_url := replace(v_url, '{{amount}}', v_amount);
  v_body_txt := (v_gateway.checkout -> 'body')::text;
  v_body_txt := replace(v_body_txt, '{{amount}}', v_amount);
  v_body_txt := replace(v_body_txt, '{{amount_cents}}',
                        ((coalesce(v_pay.amount, 0) * 100)::bigint)::text);
  v_body_txt := replace(v_body_txt, '{{order_ref}}', v_pay.receipt_no);
  v_body_txt := replace(v_body_txt, '{{item_name}}', coalesce(v_pay.notes, 'اشتراك حسابي'));
  v_body_txt := replace(v_body_txt, '{{return_url}}', 'https://hesaby.pages.dev/subscription');
  v_body_txt := public.pg_apply_template(
    v_body_txt, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets
  );
  v_url := public.pg_apply_template(v_url, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets);

  for v_key, v_val in select key, value #>> '{}' from jsonb_each(coalesce(v_gateway.checkout -> 'headers', '{}'::jsonb)) loop
    v_headers := v_headers || jsonb_build_object(
      v_key, public.pg_apply_template(v_val, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets)
    );
  end loop;

  v_req := net.http_post(
    url := v_url,
    body := v_body_txt::jsonb,
    headers := case when v_headers = '{}'::jsonb
                    then '{"Content-Type":"application/json"}'::jsonb
                    else v_headers end,
    timeout_milliseconds := 15000
  );

  update public.subscription_payments
     set checkout_started_at = now(),
         gateway_ref = coalesce(gateway_ref, 'req:' || v_req)
   where id = p_payment_id;

  perform public.admin_audit(
    'payment.checkout_start', 'subscription_payment', p_payment_id,
    v_pay.receipt_no, null, null,
    jsonb_build_object('request_id', v_req, 'gateway', v_pay.gateway_id, 'mode', v_pay.gateway_mode),
    jsonb_build_object('gateway_id', v_pay.gateway_id)
  );

  return jsonb_build_object('payment_id', p_payment_id, 'request_id', v_req, 'url', v_url);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_payment_verify(p_payment_id uuid, p_verify boolean DEFAULT true)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
  v_name   text;
begin
  perform public.require_admin_permission('revenue.write');

  select to_jsonb(sp.*), c.name into v_before, v_name
    from public.subscription_payments sp
    left join public.companies c on c.id = sp.company_id
   where sp.id = p_payment_id;

  if v_before is null then
    raise exception 'payment not found' using errcode = 'P0002';
  end if;

  update public.subscription_payments
     set status      = case when p_verify then 'received' else 'pending' end,
         verified_by = case when p_verify then auth.uid() else null end,
         verified_at = case when p_verify then now() else null end
   where id = p_payment_id
  returning to_jsonb(subscription_payments.*) into v_after;

  perform public.admin_audit(
    p_action       => case when p_verify then 'payment.verify' else 'payment.unverify' end,
    p_entity_type  => 'subscription_payment',
    p_entity_id    => p_payment_id,
    p_entity_label => v_name,
    p_reason       => null,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_perf_summary(p_days integer DEFAULT 7)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_since timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_days, 7), 90)));
  v_result jsonb;
begin
  perform public.require_admin_permission('performance.read');

  select jsonb_build_object(
    'since', v_since,
    'samples', (select count(*) from public.perf_samples where occurred_at >= v_since),
    'by_metric', (
      select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb)
        from (
          select metric,
                 count(*) as samples,
                 round(avg(value_ms)::numeric, 1) as avg_ms,
                 round(percentile_cont(0.5) within group (order by value_ms)::numeric, 1) as p50_ms,
                 round(percentile_cont(0.95) within group (order by value_ms)::numeric, 1) as p95_ms,
                 round(max(value_ms)::numeric, 1) as max_ms
            from public.perf_samples
           where occurred_at >= v_since
           group by metric
           order by count(*) desc
        ) t
    ),
    'slowest_screens', (
      select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb)
        from (
          select coalesce(screen, '(بدون شاشة)') as screen,
                 count(*) as samples,
                 round(avg(value_ms)::numeric, 1) as avg_ms,
                 round(percentile_cont(0.95) within group (order by value_ms)::numeric, 1) as p95_ms
            from public.perf_samples
           where occurred_at >= v_since
           group by 1
           order by avg(value_ms) desc
           limit 15
        ) t
    )
  ) into v_result;

  return v_result;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_plan_save(p_id uuid, p_payload jsonb, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_name      text := btrim(coalesce(p_payload ->> 'name', ''));
  v_label     text := btrim(coalesce(p_payload ->> 'label', ''));
  v_price     numeric := coalesce((p_payload ->> 'price')::numeric, 0);
  v_cycle     text := coalesce(p_payload ->> 'billing_cycle', 'monthly');
  v_package   text := nullif(btrim(coalesce(p_payload ->> 'package_key', '')), '');
  v_tier      text := nullif(btrim(coalesce(p_payload ->> 'tier', '')), '');
  v_duration  integer;
  v_features  jsonb := coalesce(p_payload -> 'features', '{}'::jsonb);
  v_before    jsonb;
  v_after     jsonb;
  v_id        uuid := p_id;
  v_int       integer;
  v_key       text;
  v_nullable  text[] := array['max_users','max_branches','max_products','max_invoices_month','max_reps','max_devices','storage_mb'];
  v_limits    jsonb := '{}'::jsonb;
begin
  perform public.require_admin_permission('subscriptions.write');

  if v_name = '' or v_label = '' then
    raise exception 'name_and_label_required' using errcode = '22023';
  end if;
  if v_cycle not in ('monthly', 'yearly', 'lifetime') then
    raise exception 'billing_cycle_invalid' using errcode = '22023';
  end if;
  if v_tier is not null and v_tier not in ('basic', 'pro') then
    raise exception 'tier_invalid' using errcode = '22023';
  end if;
  if v_price < 0 then
    raise exception 'price_negative' using errcode = '22023';
  end if;
  if v_features is not null and jsonb_typeof(v_features) <> 'object' then
    raise exception 'features_not_object' using errcode = '22023';
  end if;

  v_duration := case v_cycle when 'monthly' then 30 when 'yearly' then 365 else null end;

  -- الحدود: رقم صحيح غير سالب أو NULL (بلا حد)
  foreach v_key in array v_nullable loop
    if p_payload ? v_key and p_payload ->> v_key is not null and btrim(p_payload ->> v_key) <> '' then
      begin
        v_int := (p_payload ->> v_key)::integer;
      exception when others then
        raise exception 'limit_not_integer: %', v_key using errcode = '22023';
      end;
      if v_int < 0 then
        raise exception 'limit_negative: %', v_key using errcode = '22023';
      end if;
      v_limits := v_limits || jsonb_build_object(v_key, v_int);
    else
      v_limits := v_limits || jsonb_build_object(v_key, null);
    end if;
  end loop;

  if v_id is null then
    if exists (select 1 from public.subscription_plans p where p.name = v_name) then
      raise exception 'plan_name_taken' using errcode = '23505';
    end if;

    insert into public.subscription_plans (
      name, label, price, duration_days, tier, billing_cycle, package_key,
      max_users, max_products, max_invoices_month, max_branches, max_reps,
      max_devices, storage_mb, features, is_active, sort_order
    ) values (
      v_name, v_label, v_price, v_duration, v_tier, v_cycle, v_package,
      (v_limits ->> 'max_users')::integer,
      (v_limits ->> 'max_products')::integer,
      (v_limits ->> 'max_invoices_month')::integer,
      (v_limits ->> 'max_branches')::integer,
      (v_limits ->> 'max_reps')::integer,
      (v_limits ->> 'max_devices')::integer,
      (v_limits ->> 'storage_mb')::integer,
      v_features,
      coalesce((p_payload ->> 'is_active')::boolean, true),
      coalesce((p_payload ->> 'sort_order')::integer, 100)
    )
    returning id into v_id;

    select to_jsonb(p) into v_after from public.subscription_plans p where p.id = v_id;

    perform public.admin_audit(
      'plan.create', 'subscription_plan', v_id, v_label,
      p_reason, null, v_after, jsonb_build_object('name', v_name)
    );

    return v_after;
  end if;

  select to_jsonb(p) into v_before from public.subscription_plans p where p.id = v_id;
  if v_before is null then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;

  if exists (select 1 from public.subscription_plans p where p.name = v_name and p.id <> v_id) then
    raise exception 'plan_name_taken' using errcode = '23505';
  end if;

  update public.subscription_plans
     set name               = v_name,
         label              = v_label,
         price              = v_price,
         duration_days      = v_duration,
         tier               = v_tier,
         billing_cycle      = v_cycle,
         package_key        = v_package,
         max_users          = (v_limits ->> 'max_users')::integer,
         max_products       = (v_limits ->> 'max_products')::integer,
         max_invoices_month = (v_limits ->> 'max_invoices_month')::integer,
         max_branches       = (v_limits ->> 'max_branches')::integer,
         max_reps           = (v_limits ->> 'max_reps')::integer,
         max_devices        = (v_limits ->> 'max_devices')::integer,
         storage_mb         = (v_limits ->> 'storage_mb')::integer,
         features           = coalesce(v_features, '{}'::jsonb),
         is_active          = coalesce((p_payload ->> 'is_active')::boolean, is_active),
         sort_order         = coalesce((p_payload ->> 'sort_order')::integer, sort_order),
         updated_at         = now()
   where id = v_id
  returning to_jsonb(subscription_plans.*) into v_after;

  perform public.admin_audit(
    'plan.update', 'subscription_plan', v_id, v_label,
    p_reason, v_before, v_after, jsonb_build_object('name', v_name)
  );

  return v_after;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_plan_upsert(p_id uuid, p_name text, p_label text, p_price numeric, p_duration_days integer, p_tier text DEFAULT NULL::text, p_max_users integer DEFAULT NULL::integer, p_max_products integer DEFAULT NULL::integer, p_max_invoices_month integer DEFAULT NULL::integer, p_storage_mb integer DEFAULT NULL::integer, p_features jsonb DEFAULT '{}'::jsonb, p_is_active boolean DEFAULT true, p_sort_order integer DEFAULT 100, p_max_branches integer DEFAULT NULL::integer, p_max_reps integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_max_branches is not null and p_max_branches < 0 then
    raise exception 'max_branches_negative' using errcode = '22023';
  end if;
  if p_max_reps is not null and p_max_reps < 0 then
    raise exception 'max_reps_negative' using errcode = '22023';
  end if;

  select to_jsonb(p) into v_before
    from public.subscription_plans p where p.id = p_id;

  update public.subscription_plans
     set name               = p_name,
         label              = p_label,
         price              = p_price,
         duration_days      = p_duration_days,
         tier               = p_tier,
         max_users          = p_max_users,
         max_products       = p_max_products,
         max_invoices_month = p_max_invoices_month,
         max_branches       = p_max_branches,
         max_reps           = p_max_reps,
         storage_mb         = p_storage_mb,
         features           = coalesce(p_features, '{}'::jsonb),
         is_active          = p_is_active,
         sort_order         = p_sort_order,
         updated_at         = now()
   where id = p_id;

  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;

  select to_jsonb(p) into v_after
    from public.subscription_plans p where p.id = p_id;

  perform public.admin_audit(
    'plan.update', 'subscription_plan', p_id, p_name,
    'تعديل باقة وحدودها من لوحة المنصة',
    v_before, v_after, null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_platform_setting_set(p_key text, p_value jsonb, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('settings.write');

  if p_key is null or length(trim(p_key)) = 0 then
    raise exception 'المفتاح مطلوب' using errcode = '22023';
  end if;

  select to_jsonb(s.*) into v_before from public.platform_settings s where s.key = p_key;

  insert into public.platform_settings as ps (key, value, updated_at, updated_by)
  values (p_key, p_value, now(), auth.uid())
  on conflict (key) do update
    set value      = excluded.value,
        updated_at = now(),
        updated_by = auth.uid()
  returning to_jsonb(ps.*) into v_after;

  perform public.admin_audit(
    p_action       => 'settings.set',
    p_entity_type  => 'platform_setting',
    p_entity_id    => null,
    p_entity_label => p_key,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_reject_stock_request(p_company_id uuid, p_request_id uuid, p_admin_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;

  update custody_stock_requests set status = 'rejected', admin_notes = p_admin_notes, updated_at = now()
  where id = p_request_id and company_id = p_company_id and status = 'pending';

  if not found then raise exception 'Request not found or already processed'; end if;
  return jsonb_build_object('status', 'rejected');
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_renew_subscription(p_company_id uuid, p_plan_id uuid, p_plan_name text, p_amount numeric, p_expiry_date timestamp with time zone, p_tier text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_name        text;
  v_is_lifetime boolean;
  v_until       timestamptz;
  v_cycle       text;
  v_notes       text;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  if not public.is_platform_admin() then
    raise exception 'Only a platform admin can renew a subscription'
      using errcode = '42501';
  end if;

  if not exists (select 1 from public.companies c where c.id = p_company_id) then
    raise exception 'Company % does not exist', p_company_id
      using errcode = '23503';
  end if;

  if p_amount is null or p_amount < 0 then
    raise exception 'A renewal needs a non-negative amount'
      using errcode = '22023';
  end if;

  -- Never let an unexpected value reach companies.plan_id: the CHECK would
  -- reject it with a constraint error the admin cannot act on.
  if p_tier is not null and p_tier not in ('basic', 'pro') then
    raise exception 'Unsupported plan tier: % (allowed: basic, pro, or null)',
      p_tier
      using errcode = '22023';
  end if;

  v_name := coalesce(nullif(trim(p_plan_name), ''), 'باقة');

  -- No end date means a lifetime licence: that is how the client asks for one.
  v_is_lifetime := p_expiry_date is null;
  v_until := case
               when v_is_lifetime then timestamptz '2100-01-30 00:00:00+00'
               else p_expiry_date
             end;

  -- 'lifetime' is not an allowed billing_cycle value, so it stays null and the
  -- existing value is kept (coalesce below).
  v_cycle := case
               when v_is_lifetime then null
               when v_name ilike '%سنو%' or v_name ilike '%سنه%'
                 or v_name ilike '%year%' then 'yearly'
               when v_name ilike '%شهر%' or v_name ilike '%month%' then 'monthly'
               when v_until - now() >= interval '300 days' then 'yearly'
               else 'monthly'
             end;

  update public.companies
     set subscription_status     = 'active',
         plan_id                 = coalesce(p_tier, plan_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = coalesce(v_cycle, billing_cycle),
         is_lifetime             = v_is_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         updated_at              = now()
   where id = p_company_id;

  -- subscription_payments has no plan and no expiry column, so the note is the
  -- only place the revenue report can learn what was sold and until when.
  v_notes := 'تجديد — ' || v_name || ' — '
             || case
                  when v_is_lifetime then 'مدى الحياة'
                  else 'ينتهي ' || to_char(v_until, 'YYYY-MM-DD')
                end
             || case
                  when p_tier is null then ''
                  else ' — المستوى: ' || case p_tier
                                           when 'basic' then 'الأساسية'
                                           else 'برو'
                                         end
                end;

  insert into public.subscription_payments (
    company_id, amount, payment_method, notes, created_by
  ) values (
    p_company_id, p_amount, 'cash', v_notes, auth.uid()
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_rep_set_active(p_sales_rep_id uuid, p_active boolean, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before        public.sales_reps;
  v_company       text;
  v_email         text;
  v_sessions      int := 0;
  v_banned        boolean := false;
  v_unbanned      boolean := false;
  v_last_action   text;
begin
  perform public.require_admin_permission('users.write');

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = '22023';
  end if;

  select * into v_before from public.sales_reps where id = p_sales_rep_id;
  if not found then
    raise exception 'rep_not_found' using errcode = 'P0002';
  end if;

  select c.name into v_company from public.companies c where c.id = v_before.company_id;
  select u.email::text into v_email from auth.users u where u.id = v_before.user_id;

  update public.sales_reps
     set is_active = p_active, updated_at = now()
   where id = p_sales_rep_id;

  if v_before.user_id is not null then
    if not p_active then
      -- منع الدخول + إنهاء الجلسات المفتوحة
      update auth.users
         set banned_until = timestamptz 'infinity', updated_at = now()
       where id = v_before.user_id;
      v_banned := true;

      with gone as (delete from auth.sessions where user_id = v_before.user_id returning 1)
      select count(*) into v_sessions from gone;
    else
      -- نفكّ الحظر فقط لو آخر إجراء مسجّل على هذا المندوب هو الإيقاف
      select a.action into v_last_action
        from public.audit_logs a
       where a.entity_type = 'sales_rep' and a.entity_id = p_sales_rep_id
         and a.action in ('rep.deactivated', 'rep.activated')
       order by a.created_at desc
       limit 1;

      if v_last_action = 'rep.deactivated' then
        update auth.users
           set banned_until = null, updated_at = now()
         where id = v_before.user_id
           and banned_until is not null;
        v_unbanned := true;
      end if;
    end if;
  end if;

  perform public.admin_audit(
    case when p_active then 'rep.activated' else 'rep.deactivated' end,
    'sales_rep',
    p_sales_rep_id,
    v_company,
    btrim(p_reason),
    jsonb_build_object('is_active', v_before.is_active),
    jsonb_build_object(
      'is_active', p_active,
      'login_blocked', v_banned,
      'login_unblocked', v_unbanned,
      'sessions_terminated', v_sessions
    ),
    jsonb_build_object(
      'company_id', v_before.company_id,
      'user_id', v_before.user_id,
      'email', v_email
    )
  );

  return jsonb_build_object(
    'ok', true,
    'is_active', p_active,
    'login_blocked', v_banned,
    'login_unblocked', v_unbanned,
    'sessions_terminated', v_sessions
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_reps_list(p_company_id uuid DEFAULT NULL::uuid, p_branch_id uuid DEFAULT NULL::uuid, p_active boolean DEFAULT NULL::boolean, p_search text DEFAULT NULL::text)
 RETURNS TABLE(sales_rep_id uuid, company_id uuid, company_name text, branch_id uuid, branch_name text, user_id uuid, email text, full_name text, phone text, rep_type text, employee_code text, region text, is_active boolean, cash_balance numeric, stock_qty numeric, distinct_products integer, last_visit timestamp with time zone, sessions_count integer, devices_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('users.read');

  return query
  select sr.id,
         sr.company_id,
         c.name::text,
         sr.branch_id,
         b.name::text,
         sr.user_id,
         u.email::text,
         coalesce(p.full_name, u.email::text),
         coalesce(sr.phone, p.phone),
         sr.rep_type,
         sr.employee_code,
         sr.region,
         sr.is_active,
         coalesce(rcs.cash_balance, 0),
         coalesce(rcs.total_stock_qty, 0),
         coalesce(rcs.distinct_products, 0),
         (select max(v.visit_date) from public.sales_rep_visits v where v.sales_rep_id = sr.id),
         (select count(*)::int from auth.sessions s where s.user_id = sr.user_id),
         (select count(*)::int from public.user_devices d where d.user_id = sr.user_id)
    from public.sales_reps sr
    join public.companies c on c.id = sr.company_id
    left join public.branches b on b.id = sr.branch_id
    left join auth.users u on u.id = sr.user_id
    left join public.profiles p on p.user_id = sr.user_id
    left join public.rep_custody_summary rcs on rcs.sales_rep_id = sr.id
   where (p_company_id is null or sr.company_id = p_company_id)
     and (p_branch_id is null or sr.branch_id = p_branch_id)
     and (p_active is null or sr.is_active = p_active)
     and (
       p_search is null or btrim(p_search) = ''
       or u.email ilike '%' || btrim(p_search) || '%'
       or coalesce(p.full_name, '') ilike '%' || btrim(p_search) || '%'
       or coalesce(sr.employee_code, '') ilike '%' || btrim(p_search) || '%'
       or coalesce(sr.phone, '') ilike '%' || btrim(p_search) || '%'
       or coalesce(sr.region, '') ilike '%' || btrim(p_search) || '%'
     )
   order by c.name, sr.created_at;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_requests_feed(p_limit integer DEFAULT 60)
 RETURNS TABLE(id uuid, kind text, title text, message text, route text, created_at timestamp with time zone, is_read boolean, company_name text, customer_name text, subject text, status text, plan_label text, plan_price numeric, plan_cycle text, amount numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit, 60), 200));
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  return query
  select n.id,
         coalesce(n.kind, n.type, 'support'),
         n.title,
         n.message,
         coalesce(n.action_url, '/requests'),
         n.created_at,
         coalesce(n.is_read, false)
           or exists (
                select 1 from public.admin_notification_reads r
                 where r.notification_id = n.id and r.user_id = auth.uid()
              ),
         coalesce(c.name, cp.name),
         p.full_name,
         t.subject,
         t.status,
         coalesce(sp.label, spp.label),
         coalesce(sp.price, spp.price),
         coalesce(sp.billing_cycle, spp.billing_cycle),
         pay.amount
    from public.admin_notifications n
    left join public.support_tickets t
           on n.entity_table = 'support_tickets' and t.id = n.entity_id
    left join public.companies c on c.id = t.company_id
    left join public.profiles p on p.user_id = t.user_id
    left join public.subscription_plans sp
           on sp.id = nullif(to_jsonb(t)->>'plan_id', '')::uuid
    left join public.subscription_payments pay
           on n.entity_table = 'subscription_payments' and pay.id = n.entity_id
    left join public.companies cp on cp.id = pay.company_id
    left join public.subscription_plans spp on spp.id = pay.plan_id
   order by n.created_at desc
   limit v_limit;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_role_of(p_user uuid DEFAULT auth.uid())
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not (auth.uid() is null
          or coalesce(p_user = auth.uid(), false)
          or public.is_platform_admin()) then
    raise exception 'مش مسموحلك تشوف رتبة حساب تاني.'
      using errcode = '42501';
  end if;

  return (
    select s.role_id
      from public.admin_staff s
     where s.user_id = p_user
       and s.is_active
     limit 1
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_session_elevated()
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_sid uuid;
  v_ok  boolean := false;
begin
  if v_uid is null then
    return false;
  end if;

  begin
    v_sid := nullif(current_setting('request.jwt.claims', true)::json ->> 'session_id', '')::uuid;
  exception when others then
    return false;                       -- توكن بلا session_id: لا ترقية
  end;

  if v_sid is null then
    return false;
  end if;

  -- لا معنى لترقية حساب بلا عامل موثّق
  if not exists (
    select 1 from auth.mfa_factors f
     where f.user_id = v_uid and f.status = 'verified'
  ) then
    return false;
  end if;

  begin
    select true into v_ok
      from public.admin_session_elevations e
     where e.session_id = v_sid
       and e.user_id = v_uid
       and e.elevated_until > now()
     limit 1;
  exception when others then
    return false;                       -- أي خطأ = لا ترقية
  end;

  return coalesce(v_ok, false);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_sessions_list(p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(session_id uuid, user_id uuid, email text, full_name text, created_at timestamp with time zone, refreshed_at timestamp with time zone, not_after timestamp with time zone, ip inet, user_agent text, aal text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('devices.read');

  return query
  select s.id, s.user_id, u.email::text, p.full_name,
         s.created_at, s.refreshed_at::timestamptz, s.not_after,
         s.ip, s.user_agent, s.aal::text
    from auth.sessions s
    join auth.users u on u.id = s.user_id
    left join public.profiles p on p.user_id = s.user_id
   where p_search is null
      or length(trim(p_search)) = 0
      or u.email ilike '%' || p_search || '%'
      or p.full_name ilike '%' || p_search || '%'
   order by coalesce(s.refreshed_at, s.created_at) desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_support_grant(p_company_id uuid, p_reason text, p_minutes integer DEFAULT 60)
 RETURNS company_support_grants
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_row   public.company_support_grants;
  v_name  text;
begin
  perform public.require_admin_permission('companies.support');

  if p_reason is null or length(trim(p_reason)) = 0 then
    raise exception 'سبب الوصول مطلوب' using errcode = '22023';
  end if;
  if coalesce(p_minutes, 0) < 5 or coalesce(p_minutes, 0) > 1440 then
    raise exception 'المدة يجب أن تكون بين 5 و1440 دقيقة' using errcode = '22023';
  end if;

  select c.name into v_name from public.companies c where c.id = p_company_id;
  if v_name is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  insert into public.company_support_grants (company_id, admin_user_id, reason, expires_at)
  values (p_company_id, v_actor, p_reason, now() + make_interval(mins => p_minutes))
  returning * into v_row;

  perform public.admin_audit(
    p_action       => 'company.support_access_grant',
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_name,
    p_reason       => p_reason,
    p_after        => to_jsonb(v_row)
  );

  return v_row;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_support_list(p_search text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, subject text, company_id uuid, company_name text, status text, priority text, category text, assigned_to uuid, assignee_email text, created_at timestamp with time zone, updated_at timestamp with time zone, first_response_at timestamp with time zone, replies integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('support.read');

  return query
  select t.id, t.subject, t.company_id, c.name,
         t.status, t.priority, t.category, t.assigned_to,
         au.email::text,
         t.created_at, t.updated_at, t.first_response_at,
         (select count(*)::int from public.ticket_replies r where r.ticket_id = t.id)
    from public.support_tickets t
    left join public.companies c on c.id = t.company_id
    left join auth.users au on au.id = t.assigned_to
   where (p_status is null or p_status = '' or t.status = p_status)
     and (p_search is null or length(trim(p_search)) = 0
          or t.subject ilike '%' || p_search || '%'
          or c.name ilike '%' || p_search || '%')
   order by
     case coalesce(t.status, 'open')
       when 'open' then 0 when 'in_progress' then 1 when 'pending' then 2 else 3 end,
     t.created_at desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_support_revoke(p_grant_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_name   text;
begin
  perform public.require_admin_permission('companies.support');

  select to_jsonb(g.*), c.name into v_before, v_name
    from public.company_support_grants g
    join public.companies c on c.id = g.company_id
   where g.id = p_grant_id;

  if v_before is null then
    raise exception 'grant not found' using errcode = 'P0002';
  end if;

  update public.company_support_grants
     set revoked_at = now(), revoked_by = auth.uid()
   where id = p_grant_id;

  perform public.admin_audit(
    p_action       => 'company.support_access_revoke',
    p_entity_type  => 'company',
    p_entity_id    => (v_before->>'company_id')::uuid,
    p_entity_label => v_name,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_suspend_company(p_company_id uuid, p_suspend boolean, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_actor        uuid := auth.uid();
  v_before       jsonb;
  v_after        jsonb;
  v_company_name text;
BEGIN
  IF v_actor IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  IF p_suspend AND (p_reason IS NULL OR length(trim(p_reason)) = 0) THEN
    RAISE EXCEPTION 'suspension reason is required' USING ERRCODE = '22023';
  END IF;

  SELECT to_jsonb(c.*), c.name
    INTO v_before, v_company_name
    FROM public.companies c
   WHERE c.id = p_company_id;

  IF v_before IS NULL THEN
    RAISE EXCEPTION 'company not found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.companies
     SET is_suspended      = p_suspend,
         suspension_reason = CASE WHEN p_suspend THEN p_reason ELSE NULL END,
         updated_at        = now()
   WHERE id = p_company_id
  RETURNING to_jsonb(companies.*) INTO v_after;

  PERFORM public.audit_log_insert(
    p_actor_user_id => v_actor,
    p_action        => CASE WHEN p_suspend
                            THEN 'company.suspend'
                            ELSE 'company.unsuspend' END,
    p_entity_type   => 'company',
    p_entity_id     => p_company_id,
    p_entity_label  => v_company_name,
    p_reason        => p_reason,
    p_before        => v_before,
    p_after         => v_after
  );
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_team_list()
 RETURNS TABLE(user_id uuid, email text, full_name text, role_id text, role_name_ar text, is_active boolean, created_at timestamp with time zone, last_sign_in timestamp with time zone, mfa_enabled boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('team.read');

  return query
  select s.user_id,
         u.email::text,
         p.full_name,
         s.role_id,
         r.name_ar,
         s.is_active,
         s.created_at,
         u.last_sign_in_at,
         exists (
           select 1 from auth.mfa_factors f
            where f.user_id = s.user_id
              and f.status = 'verified'
         )
    from public.admin_staff s
    join auth.users u on u.id = s.user_id
    left join public.profiles p on p.user_id = s.user_id
    left join public.admin_roles r on r.id = s.role_id
   order by r.rank nulls last, s.created_at;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_terminate_session(p_session_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_row jsonb;
  v_email text;
begin
  perform public.require_admin_permission('devices.write');

  select to_jsonb(s.*) into v_row from auth.sessions s where s.id = p_session_id;
  if v_row is null then
    raise exception 'session not found' using errcode = 'P0002';
  end if;

  delete from auth.sessions where id = p_session_id;

  select u.email into v_email from auth.users u where u.id = (v_row->>'user_id')::uuid;

  perform public.admin_audit(
    p_action       => 'session.terminate',
    p_entity_type  => 'session',
    p_entity_id    => p_session_id,
    p_entity_label => v_email,
    p_reason       => null,
    p_before       => v_row,
    p_after        => null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_terminate_user_sessions(p_user_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count int;
  v_email text;
begin
  perform public.require_admin_permission('devices.write');

  select u.email into v_email from auth.users u where u.id = p_user_id;
  if v_email is null then
    raise exception 'user not found' using errcode = 'P0002';
  end if;

  with gone as (delete from auth.sessions where user_id = p_user_id returning 1)
  select count(*) into v_count from gone;

  perform public.admin_audit(
    p_action       => 'session.terminate_all',
    p_entity_type  => 'user',
    p_entity_id    => p_user_id,
    p_entity_label => v_email,
    p_reason       => null,
    p_before       => jsonb_build_object('sessions', v_count),
    p_after        => null
  );

  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_ticket_detail(p_ticket_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_ticket jsonb;
begin
  perform public.require_admin_permission('support.read');

  select to_jsonb(t.*) into v_ticket
    from public.support_tickets t where t.id = p_ticket_id;

  if v_ticket is null then
    raise exception 'ticket not found' using errcode = 'P0002';
  end if;

  return v_ticket || jsonb_build_object(
    'company_name', (select c.name from public.companies c where c.id = (v_ticket->>'company_id')::uuid),
    'replies', (
      select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at), '[]'::jsonb)
        from public.ticket_replies r where r.ticket_id = p_ticket_id
    ),
    'notes', (
      select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at), '[]'::jsonb)
        from public.ticket_notes n where n.ticket_id = p_ticket_id
    )
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_ticket_reply(p_ticket_id uuid, p_body text, p_is_internal boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_ticket public.support_tickets;
begin
  perform public.require_admin_permission('support.write');

  if p_body is null or length(trim(p_body)) = 0 then
    raise exception 'نص الرد مطلوب' using errcode = '22023';
  end if;

  select * into v_ticket from public.support_tickets where id = p_ticket_id;
  if v_ticket.id is null then
    raise exception 'ticket not found' using errcode = 'P0002';
  end if;

  if p_is_internal then
    insert into public.ticket_notes (ticket_id, author_id, body)
    values (p_ticket_id, v_actor, p_body);
  else
    insert into public.ticket_replies (ticket_id, sender_id, message, is_admin_reply)
    values (p_ticket_id, v_actor, p_body, true);

    update public.support_tickets
       set first_response_at = coalesce(first_response_at, now()),
           updated_at        = now(),
           updated_by        = v_actor,
           status            = case when coalesce(status, 'open') = 'open' then 'in_progress' else status end
     where id = p_ticket_id;
  end if;

  perform public.admin_audit(
    p_action       => case when p_is_internal then 'ticket.internal_note' else 'ticket.reply' end,
    p_entity_type  => 'support_ticket',
    p_entity_id    => p_ticket_id,
    p_entity_label => v_ticket.subject,
    p_reason       => null,
    p_after        => jsonb_build_object('internal', p_is_internal, 'length', length(p_body))
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_ticket_update(p_ticket_id uuid, p_status text DEFAULT NULL::text, p_priority text DEFAULT NULL::text, p_category text DEFAULT NULL::text, p_assigned_to uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('support.write');

  select to_jsonb(t.*) into v_before from public.support_tickets t where t.id = p_ticket_id;
  if v_before is null then
    raise exception 'ticket not found' using errcode = 'P0002';
  end if;

  update public.support_tickets
     set status      = coalesce(p_status, status),
         priority    = coalesce(p_priority, priority),
         category    = coalesce(p_category, category),
         assigned_to = coalesce(p_assigned_to, assigned_to),
         closed_at   = case when p_status in ('closed', 'resolved') then now() else closed_at end,
         updated_at  = now(),
         updated_by  = auth.uid()
   where id = p_ticket_id
  returning to_jsonb(support_tickets.*) into v_after;

  perform public.admin_audit(
    p_action       => 'ticket.update',
    p_entity_type  => 'support_ticket',
    p_entity_id    => p_ticket_id,
    p_entity_label => v_before->>'subject',
    p_reason       => null,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_trusted_device_create(p_label text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_uid    uuid := auth.uid();
  v_token  text;
  v_hash   text;
  v_id     uuid;
  v_count  int;
  v_oldest uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (select 1 from public.admin_staff s where s.user_id = v_uid and s.is_active) then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  if public.admin_aal() <> 'aal2' then
    raise exception 'mfa_required' using errcode = '42501';
  end if;
  if not exists (select 1 from auth.mfa_factors f where f.user_id = v_uid and f.status = 'verified') then
    raise exception 'no_verified_factor' using errcode = '42501';
  end if;

  -- سقف ٥ أجهزة: أقدم واحد يُلغى تلقائيًا
  select count(*) into v_count
    from public.admin_trusted_devices d
   where d.user_id = v_uid and d.revoked_at is null and d.expires_at > now();

  if v_count >= 5 then
    select d.id into v_oldest
      from public.admin_trusted_devices d
     where d.user_id = v_uid and d.revoked_at is null
     order by d.created_at
     limit 1;
    update public.admin_trusted_devices
       set revoked_at = now(), revoked_reason = 'auto_limit'
     where id = v_oldest;
    delete from public.admin_session_elevations where device_id = v_oldest;
  end if;

  v_token := encode(gen_random_bytes(32), 'hex');
  v_hash  := encode(sha256(convert_to(v_token, 'UTF8')), 'hex');

  insert into public.admin_trusted_devices
    (user_id, token_hash, label, user_agent, ip, expires_at)
  values (
    v_uid, v_hash,
    left(coalesce(nullif(btrim(p_label), ''), 'جهاز'), 80),
    left(public.request_header('user-agent'), 300),
    case when split_part(coalesce(public.request_header('x-forwarded-for'), ''), ',', 1)
              ~ '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'
         then split_part(public.request_header('x-forwarded-for'), ',', 1)::inet else null end,
    now() + interval '30 days'
  )
  returning id into v_id;

  perform public.admin_audit(
    'mfa.device_trusted', 'admin_user', v_uid, null,
    'تعليم جهاز موثوق لمدة ٣٠ يومًا',
    null,
    jsonb_build_object('device_id', v_id, 'label', p_label, 'expires_at', now() + interval '30 days'),
    null
  );

  return jsonb_build_object('device_id', v_id, 'token', v_token, 'expires_at', now() + interval '30 days');
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_trusted_device_revoke(p_device_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_dev public.admin_trusted_devices;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  select * into v_dev from public.admin_trusted_devices d
   where d.id = p_device_id and d.user_id = v_uid;
  if not found then
    raise exception 'device_not_found' using errcode = 'P0002';
  end if;

  update public.admin_trusted_devices
     set revoked_at = now(), revoked_reason = coalesce(nullif(btrim(p_reason), ''), 'manual')
   where id = p_device_id;

  delete from public.admin_session_elevations where device_id = p_device_id;

  perform public.admin_audit(
    'mfa.device_revoked', 'admin_user', v_uid, null,
    coalesce(nullif(btrim(p_reason), ''), 'إلغاء ثقة جهاز من مركز الأمان'),
    jsonb_build_object('device_id', p_device_id, 'label', v_dev.label),
    jsonb_build_object('revoked', true),
    null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_trusted_devices_list()
 RETURNS TABLE(device_id uuid, label text, user_agent text, ip text, created_at timestamp with time zone, last_used_at timestamp with time zone, expires_at timestamp with time zone, is_current boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_sid uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  begin
    v_sid := nullif(current_setting('request.jwt.claims', true)::json ->> 'session_id', '')::uuid;
  exception when others then
    v_sid := null;
  end;

  return query
  select d.id, d.label, d.user_agent, d.ip::text, d.created_at, d.last_used_at, d.expires_at,
         exists (
           select 1 from public.admin_session_elevations e
            where e.device_id = d.id and e.session_id = v_sid and e.elevated_until > now()
         )
    from public.admin_trusted_devices d
   where d.user_id = v_uid and d.revoked_at is null and d.expires_at > now()
   order by d.created_at desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_trusted_devices_revoke_all(p_reason text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_n int;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  update public.admin_trusted_devices
     set revoked_at = now(), revoked_reason = coalesce(nullif(btrim(p_reason), ''), 'revoke_all')
   where user_id = v_uid and revoked_at is null;
  get diagnostics v_n = row_count;

  delete from public.admin_session_elevations where user_id = v_uid;

  if v_n > 0 then
    perform public.admin_audit(
      'mfa.device_revoked', 'admin_user', v_uid, null,
      coalesce(nullif(btrim(p_reason), ''), 'إلغاء ثقة كل الأجهزة'),
      jsonb_build_object('revoked_count', v_n), jsonb_build_object('revoked_count', 0), null
    );
  end if;

  return v_n;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_update_subscription(p_company_id uuid, p_status text, p_plan_id text, p_billing_cycle text, p_subscribed_until timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_actor        uuid := auth.uid();
  v_before       jsonb;
  v_after        jsonb;
  v_company_name text;
  v_is_lifetime  boolean;
  v_until        timestamptz;
BEGIN
  IF v_actor IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  -- نمط "مدى الحياة" = active + billing_cycle = 'lifetime'.
  -- عند الإلغاء نُطفئ is_lifetime تلقائيًا (يُحفظ في before_state).
  v_is_lifetime := (p_status = 'active' AND p_billing_cycle = 'lifetime');
  v_until       := CASE WHEN v_is_lifetime THEN NULL ELSE p_subscribed_until END;

  SELECT to_jsonb(c.*), c.name
    INTO v_before, v_company_name
    FROM public.companies c
   WHERE c.id = p_company_id;

  IF v_before IS NULL THEN
    RAISE EXCEPTION 'company not found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.companies
     SET subscription_status = p_status,
         plan_id             = p_plan_id,
         billing_cycle       = p_billing_cycle,
         subscribed_until    = v_until,
         is_lifetime         = v_is_lifetime,
         updated_at          = now()
   WHERE id = p_company_id
  RETURNING to_jsonb(companies.*) INTO v_after;

  PERFORM public.audit_log_insert(
    p_actor_user_id => v_actor,
    p_action        => 'company.update_subscription',
    p_entity_type   => 'company',
    p_entity_id     => p_company_id,
    p_entity_label  => v_company_name,
    p_reason        => NULL,
    p_before        => v_before,
    p_after         => v_after
  );
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_upsert_sales_rep(p_company_id uuid, p_user_id uuid, p_rep_type text, p_branch_id uuid, p_warehouse_id uuid DEFAULT NULL::uuid, p_treasury_id uuid DEFAULT NULL::uuid, p_employee_code text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_region text DEFAULT NULL::text, p_is_active boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_branch_ok boolean;
  v_rep_id    uuid;
begin
  if public.has_company_role(p_company_id, array['owner','manager','admin']) is not true then
    raise exception 'PERMISSION_DENIED: فقط المدير أو المالك يمكنه إدارة المندوبين' using errcode = '42501';
  end if;

  if p_rep_type not in ('custody','no_custody') then
    raise exception 'VALIDATION_FAILED: rep_type يجب أن يكون custody أو no_custody' using errcode = '22023';
  end if;

  if p_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = '22023';
  end if;

  select true into v_branch_ok from public.branches where id = p_branch_id and company_id = p_company_id;
  if v_branch_ok is not true then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = '22023';
  end if;

  if not exists (select 1 from public.company_members where company_id = p_company_id and user_id = p_user_id and is_active = true) then
    raise exception 'VALIDATION_FAILED: المستخدم ليس عضوًا نشطًا في الشركة' using errcode = '22023';
  end if;

  insert into public.sales_reps (
    company_id, user_id, rep_type, branch_id, warehouse_id, treasury_id, employee_code, phone, region, is_active
  ) values (
    p_company_id, p_user_id, p_rep_type, p_branch_id, p_warehouse_id, p_treasury_id, p_employee_code, p_phone, p_region, p_is_active
  )
  on conflict (company_id, user_id) do update
    set rep_type = excluded.rep_type, branch_id = excluded.branch_id, warehouse_id = excluded.warehouse_id,
        treasury_id = excluded.treasury_id, employee_code = excluded.employee_code, phone = excluded.phone,
        region = excluded.region, is_active = excluded.is_active, updated_at = now()
  returning id into v_rep_id;

  return v_rep_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_upsert_staff(p_user_id uuid, p_role_id text, p_is_active boolean DEFAULT true, p_notes text DEFAULT NULL::text)
 RETURNS admin_staff
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor   uuid := auth.uid();
  v_role    text;
  v_before  jsonb;
  v_after   public.admin_staff;
  v_email   text;
begin
  perform public.require_admin_permission('team.write');

  if p_role_id is null or not exists (select 1 from public.admin_roles r where r.id = p_role_id) then
    raise exception 'دور غير معروف: %', p_role_id using errcode = '22023';
  end if;

  if p_user_id = v_actor then
    raise exception 'لا يمكن للموظف تغيير دوره أو حالة حسابه بنفسه' using errcode = '42501';
  end if;

  -- لا يرقّي أحد نفسه إلى super_admin، ولا يُنزع آخر super_admin
  if p_role_id = 'super_admin' and public.admin_role_of(v_actor) <> 'super_admin' then
    raise exception 'ترقية إلى مدير عام تحتاج مديرًا عامًا' using errcode = '42501';
  end if;

  select to_jsonb(s.*) into v_before from public.admin_staff s where s.user_id = p_user_id;

  if v_before is not null
     and (v_before->>'role_id') = 'super_admin'
     and (p_role_id <> 'super_admin' or p_is_active = false)
     and (select count(*) from public.admin_staff where role_id = 'super_admin' and is_active) <= 1 then
    raise exception 'لا يمكن تعطيل آخر مدير عام' using errcode = '42501';
  end if;

  insert into public.admin_staff (user_id, role_id, is_active, notes, created_by)
  values (p_user_id, p_role_id, p_is_active, p_notes, v_actor)
  on conflict (user_id) do update
    set role_id    = excluded.role_id,
        is_active  = excluded.is_active,
        notes      = coalesce(excluded.notes, public.admin_staff.notes),
        updated_at = now()
  returning * into v_after;

  select u.email into v_email from auth.users u where u.id = p_user_id;

  perform public.admin_audit(
    p_action       => 'team.upsert',
    p_entity_type  => 'admin_staff',
    p_entity_id    => p_user_id,
    p_entity_label => v_email,
    p_reason       => null,
    p_before       => v_before,
    p_after        => to_jsonb(v_after)
  );

  return v_after;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_upsert_treasury(p_company_id uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_id uuid;
  v_kind text := coalesce(p_payload->>'kind','branch');
  v_name text := p_payload->>'name';
  v_branch_id uuid := nullif(p_payload->>'branch_id','')::uuid;
  v_cash_account_id uuid := nullif(p_payload->>'cash_account_id','')::uuid;
  v_is_active boolean := coalesce((p_payload->>'is_active')::boolean, true);
  v_notes text := p_payload->>'notes';
begin
  if not has_permission(p_company_id, 'cash.write') then
    raise exception 'Permission denied: cash.write';
  end if;
  if v_kind not in ('main','branch','other') then
    raise exception 'Invalid kind. Use custody RPCs for rep_custody.';
  end if;
  if v_name is null or char_length(trim(v_name)) = 0 then
    raise exception 'name is required';
  end if;
  if v_branch_id is not null and not exists (
    select 1 from branches where id = v_branch_id and company_id = p_company_id
  ) then
    raise exception 'branch_id does not belong to company';
  end if;

  v_id := nullif(p_payload->>'id','')::uuid;

  if v_id is null then
    if v_cash_account_id is null then
      insert into cash_accounts (company_id, name, type)
      values (p_company_id, v_name, 'cash') returning id into v_cash_account_id;
    end if;
    insert into treasuries (company_id, branch_id, name, kind, cash_account_id, is_active, notes)
    values (p_company_id, v_branch_id, v_name, v_kind, v_cash_account_id, v_is_active, v_notes)
    returning id into v_id;
  else
    update treasuries set
      branch_id = v_branch_id, name = v_name, kind = v_kind,
      cash_account_id = coalesce(v_cash_account_id, cash_account_id),
      is_active = v_is_active, notes = v_notes
    where id = v_id and company_id = p_company_id;
    if not found then raise exception 'Treasury % not found', v_id; end if;
  end if;
  return v_id;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_upsert_warehouse(p_company_id uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_id uuid;
  v_kind text := coalesce(p_payload->>'kind','branch');
  v_name text := p_payload->>'name';
  v_branch_id uuid := nullif(p_payload->>'branch_id','')::uuid;
  v_is_active boolean := coalesce((p_payload->>'is_active')::boolean, true);
  v_notes text := p_payload->>'notes';
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied: owner/admin/manager only';
  end if;
  if v_kind not in ('main','branch','other') then
    raise exception 'Invalid kind. Use custody RPCs for rep_custody.';
  end if;
  if v_name is null or char_length(trim(v_name)) = 0 then
    raise exception 'name is required';
  end if;
  if v_branch_id is not null and not exists (
    select 1 from branches where id = v_branch_id and company_id = p_company_id
  ) then
    raise exception 'branch_id does not belong to company';
  end if;

  v_id := nullif(p_payload->>'id','')::uuid;

  if v_id is null then
    insert into warehouses (company_id, branch_id, name, kind, is_active, notes)
    values (p_company_id, v_branch_id, v_name, v_kind, v_is_active, v_notes)
    returning id into v_id;
  else
    update warehouses set
      branch_id = v_branch_id, name = v_name, kind = v_kind,
      is_active = v_is_active, notes = v_notes
    where id = v_id and company_id = p_company_id;
    if not found then raise exception 'Warehouse % not found', v_id; end if;
  end if;
  return v_id;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_user_detail(p_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user jsonb;
begin
  perform public.require_admin_permission('users.read');

  select jsonb_build_object(
    'user_id', u.id,
    'email', u.email,
    'created_at', u.created_at,
    'last_sign_in_at', u.last_sign_in_at,
    'email_confirmed_at', u.email_confirmed_at,
    'banned_until', u.banned_until,
    'full_name', p.full_name,
    'phone', p.phone,
    'is_platform_admin', coalesce(p.is_platform_admin, false),
    'companies', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'company_id', c.id, 'name', c.name, 'role', m.role,
               'is_active', m.is_active, 'denied_permissions', m.denied_permissions
             ) order by c.name), '[]'::jsonb)
        from public.company_members m
        join public.companies c on c.id = m.company_id
       where m.user_id = p_user_id
    ),
    'devices', (
      select coalesce(jsonb_agg(to_jsonb(d) order by d.last_seen_at desc), '[]'::jsonb)
        from public.user_devices d where d.user_id = p_user_id
    ),
    'sessions', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'session_id', s.id, 'created_at', s.created_at,
               'refreshed_at', s.refreshed_at, 'ip', s.ip, 'user_agent', s.user_agent
             ) order by coalesce(s.refreshed_at, s.created_at) desc), '[]'::jsonb)
        from auth.sessions s where s.user_id = p_user_id
    )
  ) into v_user
  from auth.users u
  left join public.profiles p on p.user_id = u.id
  where u.id = p_user_id;

  if v_user is null then
    raise exception 'user not found' using errcode = 'P0002';
  end if;

  return v_user;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_user_set_disabled(p_user_id uuid, p_disable boolean, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor  uuid := auth.uid();
  v_email  text;
  v_before jsonb;
  v_after  jsonb;
  v_sessions int := 0;
begin
  perform public.require_admin_permission('users.write');

  if p_user_id = v_actor then
    raise exception 'لا يمكن للموظف إيقاف حسابه بنفسه' using errcode = '42501';
  end if;

  if p_disable and (p_reason is null or length(trim(p_reason)) = 0) then
    raise exception 'سبب الإيقاف مطلوب' using errcode = '22023';
  end if;

  select u.email::text, jsonb_build_object('banned_until', u.banned_until)
    into v_email, v_before
    from auth.users u where u.id = p_user_id;

  if v_email is null then
    raise exception 'user not found' using errcode = 'P0002';
  end if;

  -- لا يُوقف حساب أدمن منصة من موظف ليس مديرًا عامًا
  if p_disable and exists (select 1 from public.profiles pr where pr.user_id = p_user_id and pr.is_platform_admin)
     and public.admin_role_of(v_actor) <> 'super_admin' then
    raise exception 'إيقاف حساب أدمن يحتاج مديرًا عامًا' using errcode = '42501';
  end if;

  update auth.users
     set banned_until = case when p_disable then timestamptz 'infinity' else null end,
         updated_at   = now()
   where id = p_user_id;

  if p_disable then
    with gone as (delete from auth.sessions where user_id = p_user_id returning 1)
    select count(*) into v_sessions from gone;
  end if;

  select jsonb_build_object('banned_until', u.banned_until)
    into v_after
    from auth.users u where u.id = p_user_id;

  perform public.admin_audit(
    p_action       => case when p_disable then 'user.disable' else 'user.enable' end,
    p_entity_type  => 'user',
    p_entity_id    => p_user_id,
    p_entity_label => v_email,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after || jsonb_build_object('sessions_terminated', v_sessions)
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.admin_users_list(p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(user_id uuid, email text, full_name text, phone text, created_at timestamp with time zone, last_sign_in_at timestamp with time zone, is_platform_admin boolean, is_banned boolean, companies text, companies_count integer, devices_count integer, sessions_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('users.read');

  return query
  select u.id,
         u.email::text,
         p.full_name,
         p.phone,
         u.created_at,
         u.last_sign_in_at,
         coalesce(p.is_platform_admin, false),
         (u.banned_until is not null and u.banned_until > now()),
         (select string_agg(c.name, '، ' order by c.name)
            from public.company_members m
            join public.companies c on c.id = m.company_id
           where m.user_id = u.id)::text,
         (select count(*)::int from public.company_members m where m.user_id = u.id),
         (select count(*)::int from public.user_devices d where d.user_id = u.id),
         (select count(*)::int from auth.sessions s where s.user_id = u.id)
    from auth.users u
    left join public.profiles p on p.user_id = u.id
   where p_search is null
      or length(trim(p_search)) = 0
      or u.email ilike '%' || p_search || '%'
      or p.full_name ilike '%' || p_search || '%'
      or p.phone ilike '%' || p_search || '%'
      or exists (
           select 1 from public.company_members m
             join public.companies c on c.id = m.company_id
            where m.user_id = u.id and c.name ilike '%' || p_search || '%'
         )
   order by coalesce(u.last_sign_in_at, u.created_at) desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.app_plans_catalog()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_out jsonb;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  select coalesce(jsonb_agg(x.plan_json order by x.sort_order, x.price), '[]'::jsonb)
    into v_out
    from (
      select p.sort_order,
             p.price,
             jsonb_build_object(
               'code',               p.code,
               'plan_row_id',        p.id,
               'package_key',        p.package_key,
               'name',               p.name,
               'label',              p.label,
               'billing_cycle',      p.billing_cycle,
               'price',              p.price,
               'currency',           'EGP',
               'vat_included',       p.vat_included,
               'trial_days',         p.trial_days,
               'price_lock_months',  p.price_lock_months,
               'limits_soft',        p.limits_soft,
               'price_note',         p.price_note,
               'tier',               p.tier,
               'duration_days',      p.duration_days,
               'max_users',          p.max_users,
               'max_branches',       p.max_branches,
               'max_reps',           p.max_reps,
               'max_devices',        p.max_devices,
               'max_products',       p.max_products,
               'max_invoices_month', p.max_invoices_month,
               'storage_mb',         p.storage_mb,
               'features',           p.features
             ) as plan_json
        from public.subscription_plans p
       where p.is_active
    ) x;
  return v_out;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_advance_deduction()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_remaining      numeric;
  v_advance        record;
  v_new_remaining  numeric;
  v_new_status     text;
begin
  -- Only fire on the transition into "paid with a positive deduction".
  if tg_op = 'INSERT' then
    if new.paid_at is null or coalesce(new.advances_deducted, 0) <= 0 then
      return new;
    end if;
  elsif tg_op = 'UPDATE' then
    -- Row was already paid → do nothing.
    if old.paid_at is not null then
      return new;
    end if;
    if new.paid_at is null or coalesce(new.advances_deducted, 0) <= 0 then
      return new;
    end if;
  else
    return new;
  end if;

  v_remaining := new.advances_deducted;

  -- Walk the employee's open advances, oldest first (FIFO).
  for v_advance in
    select id, remaining_amount
      from public.employee_advances
     where company_id      = new.company_id
       and employee_id     = new.employee_id
       and remaining_amount > 0
     order by advance_date asc, created_at asc
     for update
  loop
    exit when v_remaining <= 0;

    if v_advance.remaining_amount <= v_remaining then
      -- Fully deduct this advance.
      v_new_remaining := 0;
      v_new_status    := 'deducted';
      v_remaining     := v_remaining - v_advance.remaining_amount;
    else
      -- Partially deduct.
      v_new_remaining := v_advance.remaining_amount - v_remaining;
      v_new_status    := 'partially_deducted';
      v_remaining     := 0;
    end if;

    update public.employee_advances
       set remaining_amount = v_new_remaining,
           status           = v_new_status
     where id = v_advance.id;
  end loop;

  -- If any amount is still left over, the caller tried to deduct more than
  -- the employee owes. Roll back the whole salary transaction.
  if v_remaining > 0 then
    raise exception
      'المبلغ المُخصوم من السلف يتجاوز المتاح (%)', v_remaining
      using errcode = '23514';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_cashier_permission_defaults()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_defaults text[] := array[
    -- الفريق والرواتب
    'employees.view',
    'employees.manage',
    'payroll.view',
    'payroll.manage',
    'members.view',
    'members.manage',
    -- الإعدادات
    'settings.company',
    'settings.branches',
    'settings.printer',
    -- التقارير
    'reports.view',
    'reports.sales',
    'reports.inventory',
    'reports.financial',
    'reports.cash',
    'reports.export',
    -- المخزون والمشتريات والموردين
    'inventory.view',
    'inventory.adjust',
    'purchases.view',
    'purchases.create',
    'purchases.confirm',
    'purchases.cancel',
    'payments.record',
    'suppliers.view',
    'suppliers.manage',
    -- المصروفات والمحاسبة
    'expenses.view',
    'expenses.manage',
    'accounting.view',
    'accounting.manage',
    -- الأصناف: بحث من نقطة البيع بس
    'products.view',
    'products.create',
    'products.edit',
    'products.delete',
    'products.manage_units',
    -- العملاء
    'customers.view',
    'customers.manage',
    -- الخزنة: وردية بس
    'cash.manage_accounts',
    'cash.manage_categories',
    -- الفواتير: إنشاء وطباعة وإلغاء فاتورته (قرار 2026-12-14)،
    -- مفيش تعديل بنود ولا حذف
    'sales.edit',
    'sales.delete'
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_customer_balance_adjustment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_current_balance numeric(15,4);
  v_new_balance     numeric(15,4);
begin
  select balance
    into v_current_balance
    from public.customers
   where id = new.customer_id
   for update;

  if not found then
    raise exception 'Customer % not found', new.customer_id
      using errcode = '23503';
  end if;

  v_new_balance := v_current_balance + new.amount;

  update public.customers
     set balance = v_new_balance
   where id = new.customer_id;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_customer_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  update public.customers
     set balance = balance - new.amount
   where id = new.customer_id;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_purchase_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_item      record;
  v_has_items boolean;
  v_factor    numeric;
  v_account_id uuid;
begin
  if new.status <> old.status then
    -- ⬇️ عند التأكيد (draft -> confirmed)
    if old.status = 'draft' and new.status = 'confirmed' then
      select exists (
        select 1 from public.purchase_items where purchase_id = old.id
      ) into v_has_items;

      if not v_has_items then
        raise exception
          'Cannot confirm purchase % without items', old.id
          using errcode = 'check_violation';
      end if;

      -- 1. إضافة المخزون
      for v_item in
        select product_id, quantity, unit_cost, unit_id
          from public.purchase_items
         where purchase_id = old.id
      loop
        v_factor := public.unit_conversion_factor(
          v_item.product_id, v_item.unit_id
        );

        insert into public.stock_movements (
          company_id, branch_id, product_id,
          movement_type, quantity, unit_cost,
          reference_type, reference_id, created_by
        ) values (
          new.company_id,
          new.branch_id,
          v_item.product_id,
          'purchase_in',
          v_item.quantity * v_factor,
          v_item.unit_cost / v_factor,
          'purchase',
          new.id,
          auth.uid()
        );
      end loop;

      -- 2. خصم المبلغ من الخزنة — إلا لو الفاتورة ليها صف دفعة مورد:
      --    الدفعة نفسها بتكتب حركة كاش من trg_cash_from_supplier_payment،
      --    فكتابة حركة تانية هنا بتخصم نفس الفلوس مرتين.
      if new.paid_amount > 0 and not exists (
        select 1 from public.supplier_payments sp where sp.purchase_id = new.id
      ) then
        -- إيجاد حساب الخزنة المناسب (كاش / بنك / بطاقة ...)
        -- حساب الخزنة الرئيسية للكاش، مش «أول حساب بالنوع»: النوع الواحد
        -- ممكن يكون عليه أكتر من حساب (حساب فرع + حسابات عهد مندوبين)،
        -- و`limit 1` من غير `order by` كان ممكن يقع على حساب عهدة مندوب.
        v_account_id := null;
        if new.payment_method = 'cash' then
          select t.cash_account_id into v_account_id
            from public.treasuries t
           where t.company_id = new.company_id
             and t.kind = 'main'
           order by t.created_at, t.id
           limit 1;
        end if;

        if v_account_id is null then
          select id into v_account_id
          from public.cash_accounts
          where company_id = new.company_id
            and type = case
              when new.payment_method = 'cash' then 'cash'
              when new.payment_method = 'card' then 'card'
              when new.payment_method = 'bank_transfer' then 'bank'
              when new.payment_method = 'instapay' then 'instapay'
              else 'other' end
          order by created_at, id
          limit 1;
        end if;

        if v_account_id is not null then
          -- ⬇️ تم تصحيح source_id و recorded_by
          insert into public.cash_transactions (
            company_id, branch_id, account_id, direction,
            amount, source_type, source_id, recorded_by, notes
          ) values (
            new.company_id,
            new.branch_id,
            v_account_id,
            'out',  -- صادر
            new.paid_amount,
            'purchase', -- نوع الحركة
            new.id, -- source_id (رقم الفاتورة)
            auth.uid(),
            'دفعة مشتريات - فاتورة ' || coalesce(new.invoice_number, new.id::text)
          );
        end if;
      end if;

      new.confirmed_at := now();
      new.cancelled_at := null;
      return new;
    end if;

    -- ⬇️ عند الإلغاء (draft -> cancelled) - لا يحدث شيء سوى تحديث التاريخ
    if old.status = 'draft' and new.status = 'cancelled' then
      new.cancelled_at := now();
      return new;
    end if;

    -- ⬇️ عند الإلغاء (confirmed -> cancelled) - عكس كل شيء
    if old.status = 'confirmed' and new.status = 'cancelled' then
      -- 1. عكس المخزون (خصم الكميات التي أُضيفت)
      for v_item in
        select product_id, quantity, unit_cost, unit_id
          from public.purchase_items
         where purchase_id = old.id
      loop
        v_factor := public.unit_conversion_factor(
          v_item.product_id, v_item.unit_id
        );

        insert into public.stock_movements (
          company_id, branch_id, product_id,
          movement_type, quantity, unit_cost,
          reference_type, reference_id, created_by
        ) values (
          new.company_id,
          new.branch_id,
          v_item.product_id,
          'sale_out',
          -(v_item.quantity * v_factor),
          v_item.unit_cost / v_factor,
          'purchase',
          new.id,
          auth.uid()
        );
      end loop;

      -- 2. إعادة المبلغ المدفوع للخزنة — بنفس الشرط: لو الفلوس خرجت من
      --    حركة دفعة المورد، إلغاء الدفعة هو اللي بيرجّعها، مش هنا.
      if new.paid_amount > 0 and not exists (
        select 1 from public.supplier_payments sp where sp.purchase_id = new.id
      ) then
        -- حساب الخزنة الرئيسية للكاش، مش «أول حساب بالنوع»: النوع الواحد
        -- ممكن يكون عليه أكتر من حساب (حساب فرع + حسابات عهد مندوبين)،
        -- و`limit 1` من غير `order by` كان ممكن يقع على حساب عهدة مندوب.
        v_account_id := null;
        if new.payment_method = 'cash' then
          select t.cash_account_id into v_account_id
            from public.treasuries t
           where t.company_id = new.company_id
             and t.kind = 'main'
           order by t.created_at, t.id
           limit 1;
        end if;

        if v_account_id is null then
          select id into v_account_id
          from public.cash_accounts
          where company_id = new.company_id
            and type = case
              when new.payment_method = 'cash' then 'cash'
              when new.payment_method = 'card' then 'card'
              when new.payment_method = 'bank_transfer' then 'bank'
              when new.payment_method = 'instapay' then 'instapay'
              else 'other' end
          order by created_at, id
          limit 1;
        end if;

        if v_account_id is not null then
          -- ⬇️ تم تصحيح source_id و recorded_by
          insert into public.cash_transactions (
            company_id, branch_id, account_id, direction,
            amount, source_type, source_id, recorded_by, notes
          ) values (
            new.company_id,
            new.branch_id,
            v_account_id,
            'in', -- وارد
            new.paid_amount,
            'purchase_return', -- نوع الحركة
            new.id, -- source_id
            auth.uid(),
            'استرداد مشتريات ملغاة - فاتورة ' || coalesce(new.invoice_number, new.id::text)
          );
        end if;
      end if;

      new.cancelled_at := now();
      return new;
    end if;

    raise exception
      'Invalid purchase status transition: % -> %', old.status, new.status
      using errcode = 'check_violation';
  end if;

  -- منع التعديل على الفواتير المؤكدة
  if old.status <> 'draft' then
    if (new.subtotal      is distinct from old.subtotal)
       or (new.discount      is distinct from old.discount)
       or (new.tax_amount    is distinct from old.tax_amount)
       or (new.total         is distinct from old.total)
       or (new.branch_id     is distinct from old.branch_id)
       or (new.supplier_id   is distinct from old.supplier_id)
       or (new.purchase_date is distinct from old.purchase_date)
       or (new.invoice_number is distinct from old.invoice_number)
    then
      raise exception
        'Cannot modify a % purchase except notes', old.status
        using errcode = 'check_violation';
    end if;
    return new;
  end if;

  new.total := new.subtotal - new.discount + new.tax_amount;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_sale_balance_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_delta numeric(15,4);
begin
  if new.customer_id is null then
    return new;
  end if;

  -- A sale that is born confirmed: the app inserts the invoice, then confirms
  -- it, but nothing stops a sale from being written straight in as confirmed
  -- (an import, a fix, a future code path). That case used to add nothing.
  if tg_op = 'INSERT' then
    if new.status = 'confirmed' then
      v_delta := new.total - new.paid_amount;
      if v_delta <> 0 then
        update public.customers
           set balance = balance + v_delta
         where id = new.customer_id
           and company_id = new.company_id;
      end if;
    end if;
    return new;
  end if;

  if old.status = 'draft' and new.status = 'confirmed' then
    v_delta := new.total - new.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance + v_delta
       where id = new.customer_id
         and company_id = new.company_id;
    end if;
  elsif old.status = 'confirmed' and new.status = 'cancelled' then
    v_delta := old.total - old.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance - v_delta
       where id = old.customer_id
         and company_id = old.company_id;
    end if;
  elsif old.status = 'confirmed' and new.status = 'confirmed'
        and new.paid_amount is distinct from old.paid_amount then
    -- The paid amount of a confirmed invoice was edited (the app writes
    -- paid_amount directly). What is owed moves by the opposite amount: paying
    -- more lowers the balance, correcting a payment back up raises it.
    v_delta := old.paid_amount - new.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance + v_delta
       where id = new.customer_id
         and company_id = new.company_id;
    end if;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_sale_return_balance_on_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.customer_id is null then
    return new;
  end if;

  if new.status = 'confirmed'
     and new.refund_method = 'credit_note'
     and new.total > 0 then
    update public.customers
       set balance = balance - new.total
     where id = new.customer_id
       and company_id = new.company_id;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_sale_return_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item           record;
  v_sale_status    text;
  v_factor         numeric;
  v_paid           numeric(15,4);
  v_refunded       numeric(15,4);
  v_available      numeric(15,4);
  v_cash           numeric(15,4) := 0;
  v_credit         numeric(15,4) := 0;
  v_unit_cost      numeric(15,4);
begin
  if old.status = 'cancelled' then
    raise exception 'Cannot modify a cancelled return'
      using errcode = '23514';
  end if;

  if old.status = 'draft' and new.status = 'confirmed' then
    if not exists (
      select 1 from public.sale_return_items where return_id = new.id
    ) then
      raise exception 'Cannot confirm a return without items'
        using errcode = '23514';
    end if;

    if new.refund_method = 'credit_note' and new.customer_id is null then
      raise exception 'credit_note refund requires a customer'
        using errcode = '23514';
    end if;

    -- مرتجع مستقل (بدون فاتورة) وبدون عميل: الفلوس بتخرج من درج الوردية
    -- ومحدش بيتخصم من رصيده، فالاسترداد النقدي بس هو المسموح. الرصيد الدائن
    -- (credit_note) محتاج عميل — الفحص بتاعه فوق.
    if new.sale_id is null and new.customer_id is null
       and new.refund_method <> 'cash' then
      raise exception 'standalone return without a customer must be a cash refund'
        using errcode = '23514',
              hint = 'اختر «استرداد نقدي»، أو سجّل عميل لو الاسترداد رصيد.';
    end if;

    if new.sale_id is not null then
      select status into v_sale_status
        from public.sales
       where id = new.sale_id
         and company_id = new.company_id;

      if v_sale_status != 'confirmed' then
        raise exception 'Cannot confirm a return for a non-confirmed sale'
          using errcode = '23514';
      end if;
    end if;

    -- ------------------------------------------------------------------
    -- The split: cash up to what was collected, the rest as credit
    -- ------------------------------------------------------------------
    if new.refund_method in ('cash', 'card') then
      if new.sale_id is not null then
        select coalesce(s.paid_amount, 0)
          into v_paid
          from public.sales s
         where s.id = new.sale_id
           and s.company_id = new.company_id;

        select coalesce(sum(r.cash_refund_amount), 0)
          into v_refunded
          from public.sale_returns r
         where r.sale_id = new.sale_id
           and r.company_id = new.company_id
           and r.status = 'confirmed'
           and r.refund_method in ('cash', 'card')
           and r.id <> new.id;

        v_available := greatest(coalesce(v_paid, 0) - coalesce(v_refunded, 0), 0);
        v_cash := least(coalesce(new.total, 0), v_available);
        v_credit := coalesce(new.total, 0) - v_cash;

        if v_credit > 0 and new.customer_id is null then
          raise exception
            'refund exceeds the amount collected on the invoice (collected %, already refunded %, this return %) and the return has no customer',
            coalesce(v_paid, 0), coalesce(v_refunded, 0), coalesce(new.total, 0)
            using errcode = '23514',
                  hint = 'Register a customer on the invoice so the rest can be credited, or reduce the returned quantity.';
        end if;
      else
        -- مرتجع مستقل: مفيش فاتورة يتقاس عليها، فالفلوس كلها كاش من الدرج
        -- (بعميل أو من غيره) ومفيش رصيد بيتحرك.
        if new.refund_method = 'cash' then
          -- الكاش بيخرج من الدرج، والدرج بيخص شخص ووردية: لازم وردية مفتوحة
          -- لصاحب الحركة نفسها (اللي هيتسجل في cash_transactions.recorded_by).
          if public.cash_open_shift_id(
               new.company_id, coalesce(new.created_by, auth.uid())
             ) is null then
            raise exception 'standalone cash refund needs an open shift'
              using errcode = '23514',
                    hint = 'افتح وردية الأول، والاسترداد النقدي هيتسجل عليها.';
          end if;

          v_cash := coalesce(new.total, 0);
          v_credit := 0;
        else
          raise exception
            'a standalone return is credited to the customer balance only'
            using errcode = '23514',
                  hint = 'المرتجع بدون فاتورة يُضاف رصيدًا فقط.';
        end if;
      end if;
    elsif new.refund_method = 'credit_note' then
      -- "خصم من الرصيد": على المرتجع المستقل ده محتاج عميل (الفحص فوق).
      v_cash := 0;
      v_credit := coalesce(new.total, 0);
    else
      -- "بدون استرداد": goods come back, no money and no credit move.
      v_cash := 0;
      v_credit := 0;
    end if;

    new.cash_refund_amount := v_cash;
    new.credit_amount := v_credit;

    -- ------------------------------------------------------------------
    -- Stock comes back at the cost it left with
    -- ------------------------------------------------------------------
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      v_unit_cost := null;

      -- The weighted cost the goods left with on the original invoice, so the
      -- profit report reverses the same cost it charged.
      if new.sale_id is not null then
        select case
                 when sum(abs(sm.quantity)) > 0
                 then sum(abs(sm.quantity) * coalesce(sm.unit_cost, 0))
                      / sum(abs(sm.quantity))
                 else null
               end
          into v_unit_cost
          from public.stock_movements sm
         where sm.reference_type = 'sale'
           and sm.reference_id = new.sale_id
           and sm.movement_type = 'sale_out'
           and sm.product_id = v_item.product_id;
      end if;

      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity, unit_cost,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'return_in', v_item.quantity * v_factor, v_unit_cost,
        'sale_return', new.id, new.created_by
      );
    end loop;

    -- Only the credited part touches the balance: the cash part already left
    -- the drawer and does not reduce what the customer owes.
    if v_credit > 0 and new.customer_id is not null then
      update public.customers
         set balance = balance - v_credit
       where id = new.customer_id
         and company_id = new.company_id;
    end if;

    new.confirmed_at := coalesce(new.confirmed_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'cancelled' then
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      -- Negative: taking stock back out when the return is cancelled.
      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'sale_out', -(v_item.quantity * v_factor),
        'sale_return_cancel', new.id, new.created_by
      );
    end loop;

    -- The cash part is reversed by trg_cash_reverse_return_cancel; the credited
    -- part goes back on the balance here.
    if coalesce(old.credit_amount, 0) > 0 and old.customer_id is not null then
      update public.customers
         set balance = balance + old.credit_amount
       where id = old.customer_id
         and company_id = old.company_id;
    end if;

    new.cancelled_at := coalesce(new.cancelled_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'confirmed' then
    if new.total != old.total
       or new.sale_id != old.sale_id
       or new.branch_id != old.branch_id
       or new.refund_method != old.refund_method
       or new.customer_id is distinct from old.customer_id
    then
      raise exception 'Cannot modify a confirmed return except notes'
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_sale_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item      record;
  v_has_items boolean;
  v_factor    numeric;
  v_unit_cost numeric;
begin
  if new.status <> old.status then
    if old.status = 'draft' and new.status = 'confirmed' then
      select exists (select 1 from public.sale_items where sale_id = old.id) into v_has_items;
      if not v_has_items then
        raise exception 'Cannot confirm sale % without items', old.id using errcode = 'check_violation';
      end if;
      for v_item in select product_id, quantity, unit_price, unit_id from public.sale_items where sale_id = old.id loop
        v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);
        select coalesce(ib.average_cost, p.cost_price, 0) into v_unit_cost
          from public.products p
          left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = new.branch_id
         where p.id = v_item.product_id;
        if v_unit_cost is null then v_unit_cost := 0; end if;
        insert into public.stock_movements (company_id, branch_id, product_id, movement_type, quantity, unit_cost, reference_type, reference_id, created_by)
        values (new.company_id, new.branch_id, v_item.product_id, 'sale_out', -(v_item.quantity * v_factor), v_unit_cost, 'sale', new.id, auth.uid());
      end loop;
      new.confirmed_at := now();
      new.cancelled_at := null;
    elsif old.status = 'draft' and new.status = 'cancelled' then
      new.cancelled_at := now();
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      for v_item in select product_id, quantity, unit_price, unit_id from public.sale_items where sale_id = old.id loop
        v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);
        select coalesce(ib.average_cost, p.cost_price, 0) into v_unit_cost
          from public.products p
          left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = new.branch_id
         where p.id = v_item.product_id;
        if v_unit_cost is null then v_unit_cost := 0; end if;
        insert into public.stock_movements (company_id, branch_id, product_id, movement_type, quantity, unit_cost, reference_type, reference_id, created_by)
        values (new.company_id, new.branch_id, v_item.product_id, 'return_in', v_item.quantity * v_factor, v_unit_cost, 'sale', new.id, auth.uid());
      end loop;

      -- الإلغاء بيسيب أثر الدفعات في الجدول وبيعلّمها معكوسة، مش بيمسحها:
      -- «العميل دفع 7 جنيه يوم كذا» سؤال بيتبني عليه، والإجابة ما تختفيش.
      -- المجموع بيبقى صفر لأن كل قراءة بقت من `sale_payments_effective`.
      update public.sale_payments
         set reversed_at = now(),
             reversed_by = auth.uid()
       where sale_id = new.id
         and reversed_at is null;

      -- `payment_status` بيتحسب تحت من `paid_amount`، فمش بنكتبه هنا.
      new.paid_amount := 0;
      new.cancelled_at := now();
    else
      raise exception 'Invalid sale status transition: % -> %', old.status, new.status using errcode = 'check_violation';
    end if;
  else
    if old.status = 'draft' then
      new.total := new.subtotal - new.discount + new.tax_amount;
    elsif old.status = 'confirmed' then
      -- النسخة الأصلية: تمنع أي تعديل بعد التأكيد
      if (new.subtotal        is distinct from old.subtotal)
         or (new.discount      is distinct from old.discount)
         or (new.tax_amount    is distinct from old.tax_amount)
         or (new.total         is distinct from old.total)
         or (new.paid_amount   is distinct from old.paid_amount)
         or (new.branch_id     is distinct from old.branch_id)
         or (new.customer_id   is distinct from old.customer_id)
         or (new.sale_date     is distinct from old.sale_date)
         or (new.invoice_number is distinct from old.invoice_number)
      then
        raise exception 'Cannot modify a % sale except notes', old.status using errcode = 'check_violation';
      end if;
    else
      if (new.subtotal        is distinct from old.subtotal)
         or (new.discount      is distinct from old.discount)
         or (new.tax_amount    is distinct from old.tax_amount)
         or (new.total         is distinct from old.total)
         or (new.paid_amount   is distinct from old.paid_amount)
         or (new.branch_id     is distinct from old.branch_id)
         or (new.customer_id   is distinct from old.customer_id)
         or (new.sale_date     is distinct from old.sale_date)
         or (new.invoice_number is distinct from old.invoice_number)
      then
        raise exception 'Cannot modify a % sale except notes', old.status using errcode = 'check_violation';
      end if;
    end if;
  end if;

  if new.paid_amount <= 0 then
    new.payment_status := 'unpaid';
  elsif new.paid_amount >= new.total then
    new.payment_status := 'paid';
  else
    new.payment_status := 'partial';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_stock_delta(p_product_id uuid, p_unit_name text, p_delta numeric, p_reason text, p_reference_id uuid DEFAULT NULL::uuid, p_reference_type text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_device_id text DEFAULT NULL::text)
 RETURNS TABLE(unit_id uuid, stock_before numeric, stock_after numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_base RECORD;
    v_sold RECORD;
    v_factor NUMERIC;
    v_delta_base NUMERIC;
    v_before NUMERIC;
    v_after NUMERIC;
    v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    IF p_reason IN ('correction','adjustment','inventory') AND NOT is_my_admin() THEN
        RAISE EXCEPTION 'Only admins can perform % operations', p_reason USING errcode='P0003';
    END IF;

    SELECT id, factor, unit_name, is_base INTO v_sold
      FROM product_units
     WHERE product_id = p_product_id
       AND unit_name = p_unit_name
       AND tenant_id = v_tenant;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unit not found: % / %', p_product_id, p_unit_name USING errcode='P0001';
    END IF;

    v_factor := CASE WHEN v_sold.is_base THEN 1 ELSE COALESCE(v_sold.factor, 1) END;
    v_delta_base := p_delta * v_factor;

    SELECT id, stock INTO v_base
      FROM product_units
     WHERE product_id = p_product_id AND is_base = TRUE AND tenant_id = v_tenant
     FOR UPDATE;

    IF NOT FOUND THEN
        SELECT id, stock INTO v_base
          FROM product_units
         WHERE product_id = p_product_id AND tenant_id = v_tenant
         ORDER BY created_at LIMIT 1
         FOR UPDATE;
    END IF;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No units for product %', p_product_id USING errcode='P0001';
    END IF;

    v_before := COALESCE(v_base.stock, 0);
    v_after  := v_before + v_delta_base;

    IF v_after < 0 THEN
        RAISE EXCEPTION 'Insufficient stock for % (%): have %, need %',
            p_product_id, p_unit_name, v_before, ABS(v_delta_base)
            USING errcode='P0002';
    END IF;

    UPDATE product_units
       SET stock = v_after, updated_at = NOW()
     WHERE id = v_base.id;

    INSERT INTO stock_movements (
        tenant_id, product_id, unit_id, unit_name,
        delta, stock_before, stock_after,
        reason, reference_type, reference_id,
        user_id, device_id, notes
    ) VALUES (
        v_tenant, p_product_id, v_sold.id, p_unit_name,
        v_delta_base, v_before, v_after,
        p_reason, p_reference_type, p_reference_id,
        auth.uid(), p_device_id, p_notes
    );

    RETURN QUERY SELECT v_sold.id, v_before, v_after;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.apply_stock_movement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_qty      numeric(15,4);
  v_avg      numeric(15,4);
  v_new_qty  numeric(15,4);
  v_new_avg  numeric(15,4);
  v_in_cost  numeric(15,4);
  v_is_rep   boolean := false;
  v_rep_id   uuid;
  v_rep_wh   uuid;
  v_avail    numeric;
  v_prod_cost numeric(15,4);
  v_src_branch uuid;
  v_src_avg    numeric(15,4);
  v_wh_qty   numeric(15,4);
begin
  -- 0أ. التحويل بين الفروع: الحركة الواردة بتاخد متوسط تكلفة الفرع المصدر.
  if new.movement_type = 'transfer_in' and new.unit_cost is null
     and new.reference_type = 'transfer' and new.reference_id is not null then

    select sm.branch_id into v_src_branch
      from public.stock_movements sm
     where sm.reference_type = 'transfer'
       and sm.reference_id = new.reference_id
       and sm.product_id    = new.product_id
       and sm.movement_type = 'transfer_out'
     order by sm.created_at, sm.id
     limit 1;

    if v_src_branch is not null then
      select average_cost into v_src_avg
        from public.inventory_balances
       where branch_id = v_src_branch and product_id = new.product_id;

      new.unit_cost := coalesce(v_src_avg, 0);
    end if;
  end if;

  -- 0ب. تكلفة الوحدة الواردة لو الحركة جاية من غير unit_cost.
  if new.unit_cost is null and new.quantity > 0 then
    select nullif(cost_price, 0) into v_prod_cost
      from public.products where id = new.product_id;
    if v_prod_cost is not null then
      new.unit_cost := v_prod_cost;
    end if;
  end if;

  -- 1. المبيعات والمرتجعات
  if new.reference_type in ('sale', 'sale_return') and new.reference_id is not null then
    if new.reference_type = 'sale' then
      select sales_rep_id into v_rep_id from public.sales where id = new.reference_id;
    else
      select sales_rep_id into v_rep_id from public.sale_returns where id = new.reference_id;
    end if;

    if v_rep_id is not null then
      select warehouse_id into v_rep_wh from public.sales_reps where id = v_rep_id;
      if v_rep_wh is not null then
        new.warehouse_id := v_rep_wh; -- توجيه الحركة لمخزن العهدة
      end if;
    end if;
  end if;

  -- 2. حركة عهدة (نقل بين المخزن الرئيسي ومخزن العهدة).
  if new.movement_type in ('custody_in', 'custody_out')
     or new.reference_type = 'custody_transfer' then

    if new.quantity < 0 then
      if new.warehouse_id is null then
        raise exception 'custody_out without a source warehouse for product %', new.product_id
          using errcode = 'check_violation';
      end if;

      select coalesce(quantity_on_hand, 0) into v_avail
        from public.warehouse_balances
       where warehouse_id = new.warehouse_id
         and product_id   = new.product_id;

      if coalesce(v_avail, 0) < 0 then
        raise exception 'Insufficient stock in source warehouse % for product %: available %, attempted %',
          new.warehouse_id, new.product_id, coalesce(v_avail, 0) - new.quantity, abs(new.quantity)
          using errcode = 'check_violation';
      end if;
    end if;

    if new.warehouse_id is not null then
      select (kind = 'rep_custody') into v_is_rep
        from public.warehouses where id = new.warehouse_id;
    end if;

    if coalesce(v_is_rep, false) then
      return new;  -- جانب العهدة: ما يمسّش أرصدة الفرع
    end if;

    -- جانب الفرع: الصافي يتغيّر بالحركة نفسها، ومتوسط التكلفة ما يتغيّرش.
    insert into public.inventory_balances (company_id, branch_id, product_id, quantity_on_hand, average_cost)
    values (new.company_id, new.branch_id, new.product_id, 0, 0)
    on conflict (branch_id, product_id) do nothing;

    update public.inventory_balances
       set quantity_on_hand = quantity_on_hand + new.quantity,
           last_movement_at = now()
     where branch_id = new.branch_id and product_id = new.product_id;

    return new;
  end if;

  -- 2ب. حركة على مخزن عهدة من غير النوعين فوق: ما تمسّش أرصدة الفرع.
  if new.warehouse_id is not null then
    select (kind = 'rep_custody') into v_is_rep from public.warehouses where id = new.warehouse_id;

    if coalesce(v_is_rep, false) then
      if new.quantity < 0 then
        select coalesce(quantity_on_hand, 0) into v_avail
        from public.warehouse_balances
        where warehouse_id = new.warehouse_id and product_id = new.product_id;

        if coalesce(v_avail, 0) < 0 then
          raise exception 'Insufficient custody stock for product %: available %, attempted %',
            new.product_id, coalesce(v_avail, 0) - new.quantity, abs(new.quantity) using errcode = 'check_violation';
        end if;
      end if;
      return new;
    end if;
  end if;

  -- 3. الحركة العادية: رصيد الفرع + رصيد المخزن
  insert into public.inventory_balances (company_id, branch_id, product_id, quantity_on_hand, average_cost)
  values (new.company_id, new.branch_id, new.product_id, 0, 0)
  on conflict (branch_id, product_id) do nothing;

  select quantity_on_hand, average_cost into v_qty, v_avg
    from public.inventory_balances where branch_id = new.branch_id and product_id = new.product_id for update;

  if new.quantity < 0 then
    v_new_qty := v_qty + new.quantity;
    if v_new_qty < 0 then
      raise exception 'Insufficient stock for branch %, product %: current %, attempted %', new.branch_id, new.product_id, v_qty, new.quantity using errcode = 'check_violation';
    end if;
    v_new_avg := v_avg;
  else
    v_in_cost := coalesce(new.unit_cost, nullif(v_avg, 0), 0);
    v_new_qty := v_qty + new.quantity;
    if v_new_qty = 0 then v_new_avg := 0; else v_new_avg := (v_qty * v_avg + new.quantity * v_in_cost) / v_new_qty; end if;
  end if;

  update public.inventory_balances
     set quantity_on_hand = v_new_qty, average_cost = v_new_avg, last_movement_at = now()
   where branch_id = new.branch_id and product_id = new.product_id;

  -- رصيد المخزن اللي الحركة عليه: ده اللي بيخلي كل مخزن لوحده.
  --
  -- الرصيد بيتقرا من `warehouse_balances` — view على دفتر الحركات نفسه.
  -- مفيش جدول رصيد تاني بيتكتب، فالدفتر هو مصدر الحقيقة الوحيد.
  -- الحركة الحالية داخلة في الـview (التريجر AFTER)، فالمتاح قبلها =
  -- الرصيد الظاهر ناقص كمية الحركة.
  if new.warehouse_id is not null then
    select coalesce(sum(ws.quantity_on_hand), 0) into v_wh_qty
      from public.warehouse_balances ws
     where ws.warehouse_id = new.warehouse_id
       and ws.product_id   = new.product_id;

    if coalesce(v_wh_qty, 0) < 0 then
      raise exception 'Insufficient stock in warehouse % for product %: available %, attempted %',
        new.warehouse_id, new.product_id, coalesce(v_wh_qty, 0) - new.quantity, abs(new.quantity)
        using errcode = 'check_violation';
    end if;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.assert_sale_item_price(p_company_id uuid, p_product_id uuid, p_unit_id uuid, p_price numeric)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_min numeric;
  v_max numeric;
begin
  if p_product_id is null then
    raise exception 'VALIDATION_FAILED: product_id مفقود في أحد العناصر'
      using errcode = 'P0001';
  end if;

  if p_price is null then
    raise exception 'VALIDATION_FAILED: سعر الوحدة مفقود (product=%)', p_product_id
      using errcode = 'P0001';
  end if;

  if p_price < 0 then
    raise exception 'VALIDATION_FAILED: سعر الوحدة لا يمكن أن يكون سالبًا (product=%)', p_product_id
      using errcode = 'P0001';
  end if;

  -- الوحدة اختيارية: بعض المسارات مابتبعتش unit_id، وساعتها بنستخدم حدود
  -- المنتج بس.
  select coalesce(pu.min_selling_price, p.min_selling_price),
         coalesce(pu.max_selling_price, p.max_selling_price)
    into v_min, v_max
    from public.products p
    left join public.product_units pu
      on pu.product_id = p.id
     and pu.company_id = p.company_id
     and p_unit_id is not null
     and pu.unit_id = p_unit_id
   where p.id = p_product_id
     and p.company_id = p_company_id
   limit 1;

  if v_min is null and v_max is null then
    if p_price <= 0 then
      raise exception 'VALIDATION_FAILED: سعر الوحدة لازم يكون أكبر من صفر (product=%)', p_product_id
        using errcode = 'P0001';
    end if;
    return;
  end if;

  if (v_min is not null and p_price < v_min)
     or (v_max is not null and p_price > v_max) then
    raise exception 'VALIDATION_FAILED: سعر الوحدة % خارج الحدود %..% (product=%)',
      p_price, coalesce(v_min::text, '-'), coalesce(v_max::text, '+'), p_product_id
      using errcode = 'P0001';
  end if;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.assign_sale_invoice_number()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if new.invoice_number is null and new.status = 'confirmed' then
    new.invoice_number := public.next_sale_invoice_number(new.company_id);
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.assign_sale_return_number()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.return_number is null
     or trim(new.return_number) = '' then
    new.return_number := public.next_sale_return_number(new.company_id);
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.attach_rep_visit_result(p_visit_id uuid, p_sale_id uuid DEFAULT NULL::uuid, p_payment_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  update public.sales_rep_visits v
     set sale_id    = coalesce(p_sale_id, v.sale_id),
         payment_id = coalesce(p_payment_id, v.payment_id),
         updated_at = now()
   where v.id = p_visit_id
     and exists (
       select 1 from public.sales_reps sr
        where sr.id = v.sales_rep_id
          and sr.user_id = auth.uid()
     );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.audit_log_insert(p_actor_user_id uuid, p_action text, p_entity_type text, p_entity_id uuid, p_entity_label text DEFAULT NULL::text, p_reason text DEFAULT NULL::text, p_before jsonb DEFAULT NULL::jsonb, p_after jsonb DEFAULT NULL::jsonb, p_metadata jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_id          uuid;
  v_actor_email text;
BEGIN
  IF p_action IS NULL OR length(trim(p_action)) = 0 THEN
    RAISE EXCEPTION 'audit_log_insert: p_action is required'
      USING ERRCODE = '22023';
  END IF;

  IF p_actor_user_id IS NOT NULL THEN
    SELECT u.email INTO v_actor_email
      FROM auth.users u
     WHERE u.id = p_actor_user_id;
  END IF;

  INSERT INTO public.audit_logs (
    actor_user_id, actor_email, action,
    entity_type, entity_id, entity_label, reason,
    before_state, after_state, metadata
  ) VALUES (
    p_actor_user_id, v_actor_email, p_action,
    p_entity_type, p_entity_id, p_entity_label, p_reason,
    p_before, p_after, p_metadata
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.backup_company_tables()
 RETURNS TABLE(table_name text, role text, tenant_column text, parent_table text, parent_key text, child_column text, reason text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
  -- كل جدول public فيه company_id
  select c.relname::text,
         'source'::text,
         'company_id'::text,
         null::text, null::text, null::text,
         null::text
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relkind = 'r'                      -- جداول بس: الـviews ليها
                                              -- company_id في الكتالوج ومش جداول
     -- جداول نسخ يدوية اتعملت مرة ومش بيانات شركة
     and c.relname !~ '_backup_[0-9]{8}$'
     -- telemetry: مش بيانات شركة، وبتكبّر الملف من غير فايدة
     and c.relname not in ('perf_samples', 'error_samples', 'error_groups',
                           'push_dispatch_log', 'backup_restore_jobs')
     and exists (
       select 1 from pg_attribute a
        where a.attrelid = c.oid
          and a.attname  = 'company_id'
          and a.attnum   > 0
          and not a.attisdropped)

  union all

  -- جداول تابعة للشركة من غير company_id: بتوصل من الأب
  select v.t, 'indirect', null, v.p, 'id', v.c, v.why
    from (values
      ('notification_reads', 'notifications',  'notification_id',
       'قراءات إشعارات الشركة، بتوصل من notifications'),
      ('ticket_replies',     'support_tickets', 'ticket_id',
       'ردود تذاكر دعم الشركة، بتوصل من support_tickets')
    ) as v(t, p, c, why)
   where to_regclass('public.' || v.t) is not null
     and to_regclass('public.' || v.p) is not null

  union all

  -- مستبعد بمبرر: telemetry وحالة استرجاع جارية
  select v.t, 'excluded', null, null, null, null, v.why
    from (values
      ('perf_samples',        'قياسات أداء، مش بيانات شركة'),
      ('error_samples',       'عينات أخطاء، مش بيانات شركة'),
      ('error_groups',        'تجميع أخطاء، مش بيانات شركة'),
      ('push_dispatch_log',   'سجل إرسال إشعارات، مش بيانات شركة'),
      ('backup_restore_jobs', 'حالة استرجاع جارٍ، مش بيانات شركة')
    ) as v(t, why)
   where to_regclass('public.' || v.t) is not null

  union all

  -- صف الشركة نفسه: بيانات الهوية بس
  select 'companies', 'tenant', null, null, null, null,
         'بيانات الهوية بس؛ الاشتراك والخطة والتجميد ملك لوحة المنصة';
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.backup_cyclic_tables(p_tables text[])
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
declare
  v_left  text[] := p_tables;
  v_ready text[];
  v_round int := 0;
begin
  v_left := array(select distinct x from unnest(v_left) as x);

  while coalesce(array_length(v_left, 1), 0) > 0 and v_round < 200 loop
    v_round := v_round + 1;

    select array_agg(distinct t) into v_ready
      from unnest(v_left) as t
     where not exists (
       select 1
         from pg_constraint c
        where c.contype = 'f'
          and c.conrelid::regclass::text  = t
          and c.confrelid::regclass::text = any (v_left)
          and c.confrelid::regclass::text <> t);

    exit when v_ready is null;
    v_left := array(select x from unnest(v_left) as x where x <> all (v_ready));
  end loop;

  -- جدول بيشاور على نفسه كمان بيتعامل كدورة: صفوفه ممكن تشاور على صفوف لاحقة
  -- في نفس البيان.
  return coalesce(v_left, array[]::text[]) || coalesce((
    select array_agg(t.table_name order by t.table_name)
      from public.backup_company_tables() t
     where t.table_name = any (p_tables)
       and exists (select 1 from pg_constraint c
                    where c.contype = 'f'
                      and c.conrelid::regclass::text = t.table_name
                      and c.confrelid::regclass::text = t.table_name)
  ), array[]::text[]);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.backup_delete_order(p_tables text[])
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
declare
  v_left  text[] := array(select distinct x from unnest(coalesce(p_tables, array[]::text[])) x);
  v_out   text[] := array[]::text[];
  v_ready text[];
  v_pick  text;
  v_round int := 0;
begin
  while coalesce(array_length(v_left, 1), 0) > 0 and v_round < 200 loop
    v_round := v_round + 1;

    -- جاهز للمسح: مفيش جدول فاضل بيشاور عليه بقيد مش قابل للكسر.
    select array_agg(t order by t) into v_ready
      from unnest(v_left) t
     where not exists (
       select 1
         from pg_constraint c
         join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
        where c.contype = 'f'
          and c.confrelid = ('public.' || t)::regclass
          and c.conrelid::regclass::text = any (v_left)
          and c.conrelid::regclass::text <> t);

    if coalesce(array_length(v_ready, 1), 0) = 0 then
      -- دورة مقفولة: بنكسرها بأول جدول، وقيده الاختياري بيتصفّر وقت المسح.
      select t into v_pick from unnest(v_left) t order by t limit 1;
      v_ready := array[v_pick];
    end if;

    v_out := v_out || v_ready;
    v_left := array(select x from unnest(v_left) x where not (x = any (v_ready)));
  end loop;

  return v_out;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.backup_restore_triggers_on()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
declare
  v_t text;
begin
  for v_t in
    select t.table_name from public.backup_company_tables() t
     where t.role in ('source', 'indirect')
  loop
    execute format('alter table public.%I enable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances enable trigger user';
  end if;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.backup_table_order(p_tables text[])
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
declare
  v_order text[] := array[]::text[];
  v_left  text[] := p_tables;
  v_ready text[];
  v_round int := 0;
begin
  -- مدخلات فاضية من التكرار: تكرار جدول في الترتيب معناه إدخاله مرتين.
  v_left := array(select distinct x from unnest(v_left) as x);

  while coalesce(array_length(v_left, 1), 0) > 0 and v_round < 200 loop
    v_round := v_round + 1;

    select array_agg(distinct t order by t) into v_ready
      from unnest(v_left) as t
     where not exists (
       select 1
         from pg_constraint c
        where c.contype = 'f'
          and c.conrelid::regclass::text  = t
          and c.confrelid::regclass::text = any (v_left)
          and c.confrelid::regclass::text <> t);

    exit when v_ready is null;

    v_order := v_order || v_ready;
    v_left  := array(select x from unnest(v_left) as x where x <> all (v_ready));
  end loop;

  -- الباقي في دورات: بيتحط في الآخر، ومسار التأجيل بيتعامل معاه.
  if coalesce(array_length(v_left, 1), 0) > 0 then
    v_order := v_order || v_left;
  end if;

  return v_order;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.block_duplicate_stock_request()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    declare
      v_duplicate uuid;
    begin
      if coalesce(lower(new.status), 'pending') <> 'pending' then
        return new;
      end if;

      select r.id
        into v_duplicate
        from public.custody_stock_requests r
       where r.company_id = new.company_id
         and r.sales_rep_id = new.sales_rep_id
         and coalesce(lower(r.status), 'pending') = 'pending'
         and r.created_at > now() - interval '10 minutes'
         and md5(coalesce(r.items, 'null'::jsonb)::text)
             = md5(coalesce(new.items, 'null'::jsonb)::text)
       limit 1;

      if v_duplicate is not null then
        raise exception 'duplicate of stock request %', v_duplicate
          using errcode = '23505';
      end if;

      return new;
    end;
    $function$


-- ==========

CREATE OR REPLACE FUNCTION public.block_purchase_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception
    'Purchases cannot be deleted; set status = cancelled instead'
    using errcode = 'check_violation';
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.block_sale_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception
    'Sales cannot be deleted; set status = cancelled instead'
    using errcode = 'check_violation';
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.block_sale_return_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if old.status != 'draft' then
    raise exception 'Cannot delete a % return', old.status
      using errcode = '23514';
  end if;
  return old;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cancel_stock_count_session(p_session_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_company_id uuid;
  v_status     text;
begin
  select company_id, status
    into v_company_id, v_status
  from public.stock_count_sessions
  where id = p_session_id;

  if v_company_id is null then
    raise exception 'Not found: stock_count_session %', p_session_id
      using errcode = 'P0002';
  end if;

  if public.is_company_member(v_company_id) is distinct from true then
    raise exception 'Permission denied: not a member'
      using errcode = '42501';
  end if;

  if public.has_permission(v_company_id, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'Validation failed: session is %, not draft', v_status
      using errcode = '22023';
  end if;

  update public.stock_count_sessions
  set status = 'cancelled',
      cancelled_at = now(),
      updated_at = now()
  where id = p_session_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_accounts_validate_gl_code()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_kind text;
  v_side text;
begin
  if new.gl_code is null then
    return new;
  end if;

  -- الخزنة الرئيسية بتفضل على حساب النوع (1101/1102) وما بتتقاسش بكود.
  if exists (
    select 1 from public.treasuries t
     where t.cash_account_id = new.id and t.kind = 'main'
  ) then
    raise exception 'حساب الخزنة الرئيسية % مينفعش ياخد كود GL (%)', new.id, new.gl_code
      using errcode = 'check_violation';
  end if;

  select a.kind, a.normal_side into v_kind, v_side
    from public.gl_accounts a
   where a.company_id = new.company_id
     and a.code = new.gl_code;

  if v_kind is null then
    raise exception 'مفيش حساب GL بكود % في الشركة %', new.gl_code, new.company_id
      using errcode = 'check_violation';
  end if;

  if v_kind <> 'asset' or v_side <> 'debit' then
    raise exception 'حساب GL % نوعه «%» وطبيعته «%» — لازم asset/debit', new.gl_code, v_kind, v_side
      using errcode = 'check_violation';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_category_id(p_company_id uuid, p_name text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id
    from public.cash_categories
   where company_id = p_company_id
     and name       = p_name
   limit 1;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_default_account_id(p_company_id uuid, p_type text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id
    from public.cash_accounts
   where company_id = p_company_id
     and type       = p_type
     and is_active  = true
   order by created_at
   limit 1;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_ensure_account(p_company_id uuid, p_type text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id   uuid;
  v_name text;
  v_try  text;
begin
  select a.id into v_id
    from public.cash_accounts a
   where a.company_id = p_company_id
     and a.type       = p_type
     and a.is_active
   order by a.created_at
   limit 1;

  if v_id is not null then
    return v_id;
  end if;

  if p_type is null or p_type = 'cash' then
    return null;
  end if;

  perform pg_advisory_xact_lock(hashtext(p_company_id::text || ':' || p_type));

  select a.id into v_id
    from public.cash_accounts a
   where a.company_id = p_company_id
     and a.type       = p_type
     and a.is_active
   order by a.created_at
   limit 1;

  if v_id is not null then
    return v_id;
  end if;

  -- مفيش حساب نشط بالنوع ده: نعمل واحد جديد. الحساب الموقوف مش بنلمسه،
  -- والاسم لازم يكون فريد لكل شركة فبنزوّد التاريخ لو الاسم محجوز.
  v_name := case p_type
              when 'card'     then 'حساب البطاقة'
              when 'bank'     then 'حساب البنك'
              when 'instapay' then 'حساب إنستاباي'
              else 'حساب ' || p_type
            end;
  v_try := v_name;

  if exists (
    select 1 from public.cash_accounts a
     where a.company_id = p_company_id and a.name = v_try
  ) then
    v_try := v_name || ' ' || to_char(now(), 'YYYYMMDD-HH24MISS');
  end if;

  insert into public.cash_accounts (company_id, name, type, is_active)
  values (p_company_id, v_try, p_type, true)
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_guard_custody_transfer_account()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_account uuid;
begin
  if new.source_type not in ('custody_transfer_in', 'custody_transfer_out') then
    return new;
  end if;

  if new.treasury_id is null then
    -- الرجل الداخلة لازم تعرف خزنتها، وإلا مفيش طريقة نعرف حسابها.
    if new.source_type = 'custody_transfer_in' then
      raise exception 'حركة عهدة داخلة من غير خزنة — مينفعش تتسجل'
        using errcode = 'check_violation';
    end if;
    return new;
  end if;

  select t.cash_account_id into v_account
    from public.treasuries t where t.id = new.treasury_id;

  if v_account is null then
    raise exception 'الخزنة % من غير حساب نقدي — اربطها الأول', new.treasury_id
      using errcode = 'check_violation';
  end if;

  if new.account_id is distinct from v_account then
    raise exception 'حركة % على خزنة % لازم تتسجل على حسابها % مش %',
      new.source_type, new.treasury_id, v_account, new.account_id
      using errcode = 'check_violation';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_guard_document_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_types text[];
  v_count int;
begin
  v_types := case tg_table_name
               when 'sales'              then array['sale', 'sale_return']
               when 'sale_returns'       then array['sale_return']
               when 'purchases'          then array['purchase', 'purchase_return']
               when 'purchase_returns'   then array['purchase_return']
               when 'customer_payments'  then array['customer_payment', 'customer_refund']
               when 'supplier_payments'  then array['supplier_payment', 'supplier_refund']
               when 'expenses'           then array['expense']
               when 'employee_salaries'  then array['salary']
               else array[]::text[]
             end;

  if array_length(v_types, 1) is null then
    return old;
  end if;

  select count(*) into v_count
    from public.cash_transactions ct
   where ct.source_id = old.id
     and ct.source_type = any (v_types)
     and (ct.company_id = old.company_id or old.company_id is null);

  if v_count > 0 then
    raise exception
      'مينفعش تمسح مستند من «%» ليه % حركة نقدية مسجّلة. اعكس الحركة أو ألغي المستند بدل ما تمسحه.',
      tg_table_name, v_count
      using errcode = 'restrict_violation';
  end if;

  return old;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_method_to_account_type(p_method text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when p_method in ('card', 'credit_card') then 'card'
    when p_method = 'bank_transfer' then 'bank'
    when p_method = 'instapay' then 'instapay'
    else 'cash'
  end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_open_shift_id(p_company_id uuid, p_user_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.id
    from public.shifts s
   where s.company_id = p_company_id
     and s.user_id = p_user_id
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_record_sale_payment(p_company_id uuid, p_sale_id uuid, p_sale_payment_id uuid, p_amount numeric, p_method text, p_created_by uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type          text;
  v_account_id    uuid;
  v_category_id   uuid;
  v_category_name text;
  v_rep_treasury  uuid;
  v_rep_account   uuid;
begin
  -- Already recorded for this leg: nothing to do.
  if exists (
    select 1 from public.cash_transactions
     where sale_payment_id = p_sale_payment_id
  ) then
    return;
  end if;

  v_type := public.cash_method_to_account_type(p_method);

  -- الحساب بنوع طريقة الدفع بالظبط. مفيش رجوع للكاش: دفع بطاقة على درج
  -- الكاش بيخلي الدرج المتوقع أكبر من اللي فيه فعلاً.
  v_account_id := public.cash_ensure_account(p_company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = 'cash_account_missing',
      detail  = format('No active cash account for company %s.', p_company_id),
      hint    = 'اعمل حساب كاش للشركة من الخزنة قبل تسجيل بيع نقدي.';
  end if;

  -- كاش بيع المندوب بيروح خزنة عهدته، مش خزنة الفرع.
  --
  -- الـtrigger `trg_cash_transactions_fill_treasury` بيحترم `treasury_id` لو
  -- موجود (بيبدأ بـ`if new.treasury_id is null`)، فمش محتاج تعديل. المشكلة
  -- كانت إن الدالة دي عمرها ما حطت `treasury_id`، فالـtrigger كان بيختار
  -- خزنة الفرع الرئيسية.
  --
  -- بيع المندوب النقدي هو نفسه نقدية خزنة عهدته: الوردية بتفتح على رصيد
  -- العهدة، فلو الحركة اتسجلت على خزنة الفرع، إغلاق الوردية ما يتطابقش أبدًا.
  -- البطاقة بتفضل على حساب البطاقة (العهدة نقدية).
  if v_type = 'cash' then
    select t.id, t.cash_account_id
      into v_rep_treasury, v_rep_account
      from public.sales s
      join public.sales_reps sr on sr.id = s.sales_rep_id
      join public.treasuries t  on t.id = sr.treasury_id
     where s.id = p_sale_id
       and s.company_id = p_company_id
       and t.kind = 'rep_custody'
       and t.is_active
     limit 1;

    if v_rep_treasury is not null and v_rep_account is not null then
      v_account_id := v_rep_account;
    end if;
  end if;

  v_category_name := case
    when v_type = 'cash' then 'بيع نقدي'
    else 'بيع بطاقة'
  end;
  v_category_id := public.cash_category_id(p_company_id, v_category_name);

  insert into public.cash_transactions (
    company_id,
    account_id,
    category_id,
    direction,
    amount,
    source_type,
    source_id,
    reference,
    recorded_by,
    sale_payment_id,
    treasury_id
  ) values (
    p_company_id,
    v_account_id,
    v_category_id,
    'in',
    p_amount,
    'sale',
    p_sale_id,
    'دفعة من بيع',
    coalesce(p_created_by, auth.uid()),
    p_sale_payment_id,
    v_rep_treasury
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_report_breakdown(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(bucket_kind text, bucket_id uuid, bucket_name text, source_type text, direction text, total numeric, movements_count bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select 'account'::text, t.account_id, ca.name, null::text,
           t.direction, sum(t.amount), count(*)
      from public.cash_transactions t
      left join public.cash_accounts ca on ca.id = t.account_id
     where t.company_id = p_company_id
       and (p_from is null or t.transaction_date >= p_from)
       and (p_to is null or t.transaction_date <= p_to)
     group by t.account_id, ca.name, t.direction
  union all
    select 'category'::text, t.category_id, cc.name, t.source_type,
           t.direction, sum(t.amount), count(*)
      from public.cash_transactions t
      left join public.cash_categories cc on cc.id = t.category_id
     where t.company_id = p_company_id
       and (p_from is null or t.transaction_date >= p_from)
       and (p_to is null or t.transaction_date <= p_to)
     group by t.category_id, cc.name, t.source_type, t.direction;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_report_totals(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(opening_balance numeric, total_in numeric, total_out numeric, closing_balance numeric, movements_count bigint, cash_in numeric, cash_out numeric, card_in numeric, card_out numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_opening numeric := 0;
  v_in numeric := 0;
  v_out numeric := 0;
  v_count bigint := 0;
  v_cash_in numeric := 0;
  v_cash_out numeric := 0;
  v_card_in numeric := 0;
  v_card_out numeric := 0;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_from is not null then
    select coalesce(sum(
             case when t.direction = 'in' then t.amount else -t.amount end
           ), 0)
      into v_opening
      from public.cash_transactions t
     where t.company_id = p_company_id
       and t.transaction_date < p_from;
  end if;

  select
    coalesce(sum(case when t.direction = 'in' then t.amount else 0 end), 0),
    coalesce(sum(case when t.direction = 'out' then t.amount else 0 end), 0),
    count(*),
    coalesce(sum(case when t.direction = 'in'
                       and ca.type = 'cash' then t.amount else 0 end), 0),
    coalesce(sum(case when t.direction = 'out'
                       and ca.type = 'cash' then t.amount else 0 end), 0),
    coalesce(sum(case when t.direction = 'in'
                       and ca.type = 'card' then t.amount else 0 end), 0),
    coalesce(sum(case when t.direction = 'out'
                       and ca.type = 'card' then t.amount else 0 end), 0)
    into v_in, v_out, v_count, v_cash_in, v_cash_out, v_card_in, v_card_out
    from public.cash_transactions t
    left join public.cash_accounts ca on ca.id = t.account_id
   where t.company_id = p_company_id
     and (p_from is null or t.transaction_date >= p_from)
     and (p_to is null or t.transaction_date <= p_to);

  return query select
    v_opening,
    v_in,
    v_out,
    v_opening + v_in - v_out,
    v_count,
    v_cash_in,
    v_cash_out,
    v_card_in,
    v_card_out;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_reverse_source(p_company_id uuid, p_source_type text, p_source_id uuid, p_reference text, p_actor uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row          record;
  v_new_id       uuid;
  v_total        numeric(15,4) := 0;
  v_direction    text;
  v_category     uuid;
  v_actor        uuid := coalesce(p_actor, auth.uid());
  v_shift_id     uuid;
  v_row_shift    uuid;
  v_row_is_cash  boolean;
begin
  for v_row in
    select ct.id, ct.company_id, ct.account_id, ct.category_id, ct.direction,
           ct.amount, ct.reference, ct.transaction_date,
           ca.type as account_type
      from public.cash_transactions ct
      left join public.cash_accounts ca on ca.id = ct.account_id
     where ct.company_id  = p_company_id
       and ct.source_type = p_source_type
       and ct.source_id   = p_source_id
       and ct.reversed_by is null
       and ct.reversal_of is null
     order by ct.transaction_date, ct.created_at, ct.id
  loop
    -- Only a cash movement touches the drawer, so only a cash movement needs
    -- an open shift. A card refund reverses on the card account and stays out
    -- of the cash count entirely.
    v_row_is_cash := coalesce(v_row.account_type, 'cash') = 'cash';
    v_row_shift   := null;

    if v_row_is_cash then
      if v_shift_id is null then
        v_shift_id := public.cash_open_shift_id(p_company_id, v_actor);
      end if;
      if v_shift_id is null then
        raise exception using
          errcode = 'P0001',
          message = 'shift_required',
          detail  = 'A cancellation was refused because the person cancelling has no open shift.',
          hint    = 'Open a shift first, then cancel the invoice.';
      end if;
      v_row_shift := v_shift_id;
    end if;

    v_direction := case when v_row.direction = 'in' then 'out' else 'in' end;

    -- Say what the movement is, not what it undoes.
    v_category := public.cash_category_id(p_company_id, 'استرداد نقدي');
    if v_category is null then
      v_category := v_row.category_id;
    end if;

    insert into public.cash_transactions (
      company_id, account_id, category_id, direction, amount,
      source_type, source_id, reference, notes, recorded_by,
      reversal_of, transaction_date, shift_id
    ) values (
      v_row.company_id,
      v_row.account_id,
      v_category,
      v_direction,
      v_row.amount,
      p_source_type,
      p_source_id,
      p_reference,
      'عكس الحركة: ' || coalesce(v_row.reference, ''),
      v_actor,
      v_row.id,
      now(),
      v_row_shift
    )
    returning id into v_new_id;

    update public.cash_transactions
       set reversed_by = v_new_id
     where id = v_row.id;

    v_total := v_total + v_row.amount;
  end loop;

  return v_total;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.cash_transactions_default_treasury()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.treasury_id is not null then
    return new;
  end if;

  select t.id
    into new.treasury_id
    from public.treasuries t
   where t.company_id = new.company_id
     and t.kind = 'main'
     and t.is_active
     and t.branch_id is null
   order by t.created_at, t.id
   limit 1;

  if new.treasury_id is null and new.branch_id is not null then
    select t.id
      into new.treasury_id
      from public.treasuries t
     where t.company_id = new.company_id
       and t.kind = 'main'
       and t.is_active
       and t.branch_id = new.branch_id
     order by t.created_at, t.id
     limit 1;
  end if;

  if new.treasury_id is null then
    select t.id
      into new.treasury_id
      from public.treasuries t
     where t.company_id = new.company_id
       and t.kind = 'main'
       and t.is_active
     order by t.created_at, t.id
     limit 1;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.check_product_unit_not_base()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_default_unit_id uuid;
begin
  select default_unit_id into v_default_unit_id
    from public.products
   where id = new.product_id;

  if v_default_unit_id is null then
    return new;
  end if;

  if v_default_unit_id = new.unit_id then
    raise exception
      'The base unit of product % cannot also appear in product_units.',
      new.product_id
      using errcode = 'check_violation';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.clear_rep_target(p_company_id uuid, p_sales_rep_id uuid, p_kind text, p_effective_from date DEFAULT NULL::date)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_from date := date_trunc('month', coalesce(p_effective_from, current_date))::date;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can clear a target'
      using errcode = '42501';
  end if;

  if v_from < date_trunc('month', current_date)::date then
    raise exception 'A closed month cannot be changed (% < %)', v_from, date_trunc('month', current_date)::date
      using errcode = '22023';
  end if;

  delete from public.rep_target_settings
  where company_id = p_company_id
    and sales_rep_id is not distinct from p_sales_rep_id
    and kind = p_kind
    and effective_from = v_from;

  return found;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.close_shift_with_count(p_shift_id uuid, p_counted_cash numeric, p_notes text DEFAULT NULL::text)
 RETURNS shifts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_shift       public.shifts;
  v_movement    numeric;
  v_expected    numeric;
  v_has_opening boolean;
  v_actor       uuid := auth.uid();
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  -- الملكية: العضو النشط في نفس الشركة، وبعدها إما صاحب الوردية أو دور
  -- إداري. الرد واحد في الحالتين عشان ما نسرّبش وجود وردية لغير أعضاء الشركة.
  if v_actor is not null then
    if not public.is_company_member(v_shift.company_id) then
      raise exception using errcode = 'P0001', message = 'shift_not_found';
    end if;

    if v_shift.user_id is distinct from v_actor
       and not public.has_company_role(
             v_shift.company_id,
             array['owner', 'admin', 'manager']
           ) then
      raise exception using
        errcode = '42501',
        message = 'shift_not_yours',
        detail  = 'Only the person whose shift this is, or an owner/admin/manager of the company, can close it.',
        hint    = 'Ask a manager to close the shift.';
    end if;
  end if;

  if v_shift.status <> 'open' then
    raise exception using errcode = 'P0001', message = 'shift_already_closed';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception using errcode = 'P0001', message = 'counted_cash_required';
  end if;

  -- اللي بيتعد في الدرج هو حركات حسابات الكاش. بطاقة أو بنك أو إنستاباي
  -- مش موجودين في الدرج، فمش بيدخلوا في المتوقع.
  select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
    into v_movement
    from public.cash_transactions ct
    join public.cash_accounts ca on ca.id = ct.account_id
   where ct.shift_id = p_shift_id
     and ca.type     = 'cash';

  -- الوردية اللي ليها حركة افتتاحي: الافتتاحي داخل في الحركات خلاص.
  -- الوردية اللي ملهاش (قديمة، أو مفتوحة قبل ما التريجر يتنفذ): الأساس القديم.
  select exists (
    select 1 from public.cash_transactions ct
     where ct.shift_id = p_shift_id
       and ct.source_type = 'shift_opening'
  ) into v_has_opening;

  if v_has_opening then
    v_expected := v_movement;
  else
    v_expected := coalesce(v_shift.opening_float, v_shift.opening_balance, 0) + v_movement;
  end if;

  update public.shifts
     set status                  = 'closed',
         closed_at               = now(),
         opening_float           = coalesce(v_shift.opening_float, v_shift.opening_balance, 0),
         counted_cash            = p_counted_cash,
         expected_closing_balance = v_expected,
         actual_closing_balance  = p_counted_cash,
         variance                = p_counted_cash - v_expected,
         notes                   = coalesce(p_notes, v_shift.notes)
   where id = p_shift_id
  returning * into v_shift;

  return v_shift;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_export(p_company_id uuid, p_tables text[] DEFAULT NULL::text[], p_offset integer DEFAULT 0, p_limit integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_name     text;
  v_parts    text[] := array[]::text[];
  v_counts   text[] := array[]::text[];
  v_fp       text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_skipped  jsonb  := '{}'::jsonb;
  v_gaps     jsonb  := '{}'::jsonb;
  v_rec      record;
  v_order_col text;
  v_result   jsonb;
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'النسخة الاحتياطية الكاملة للمالك بس'
      using errcode = '42501';
  end if;

  -- تصدير شركة كبيرة بيعدّي مهلة الـ8 ثواني الافتراضية.
  perform set_config('statement_timeout', '300s', true);

  select c.name into v_name from public.companies c where c.id = p_company_id;
  if v_name is null then
    raise exception 'company not found' using errcode = '22023';
  end if;

  for v_rec in
    select * from public.backup_company_tables() order by table_name
  loop
    -- تصدير على دفعات: بناخد الجداول المطلوبة بس في النداء الواحد.
    if p_tables is not null and not (v_rec.table_name = any (p_tables)) then
      continue;
    end if;

    if v_rec.role in ('derived', 'excluded') then
      v_skipped := v_skipped || jsonb_build_object(
        v_rec.table_name, v_rec.reason);
      continue;
    end if;

    if to_regclass('public.' || v_rec.table_name) is null then
      v_gaps := v_gaps || jsonb_build_object(
        v_rec.table_name, 'الجدول مش موجود في القاعدة دي');
      continue;
    end if;

    v_tables := v_tables || v_rec.table_name;

    if v_rec.role = 'tenant' then
      v_parts := v_parts || format(
        'select %L as k, (select jsonb_build_array(jsonb_build_object('
        '''name'', c.name, ''legal_name'', c.legal_name, '
        '''tax_number'', c.tax_number, '
        '''commercial_register'', c.commercial_register, '
        '''phone'', c.phone, ''email'', c.email, ''address'', c.address, '
        '''currency'', c.currency, ''timezone'', c.timezone, '
        '''logo_url'', c.logo_url)) '
        'from public.companies c where c.id = $1) as v',
        v_rec.table_name);
      v_counts := v_counts || format(
        'select %L as k, to_jsonb((select count(*) from public.companies c where c.id = $1)) as v',
        v_rec.table_name);

    elsif v_rec.role = 'indirect' then
      v_parts := v_parts || format(
        'select %L as k, coalesce((select jsonb_agg(to_jsonb(t)) from public.%I t '
        'where t.%I in (select p.id from public.%I p where p.company_id = $1)), ''[]''::jsonb) as v',
        v_rec.table_name, v_rec.table_name, v_rec.child_column,
        v_rec.parent_table);
      v_counts := v_counts || format(
        'select %L as k, to_jsonb((select count(*) from public.%I t where t.%I in '
        '(select p.id from public.%I p where p.company_id = $1))) as v',
        v_rec.table_name, v_rec.table_name, v_rec.child_column,
        v_rec.parent_table);

    elsif p_limit is not null then
      -- صفحة من جدول واحد: كل نداء لازم يخلص في ثواني، مش 30.
      -- id لو موجود (ترتيب ثابت)، وإلا ctid.
      v_order_col := case when exists (
        select 1 from pg_attribute a
         where a.attrelid = ('public.' || v_rec.table_name)::regclass
           and a.attname = 'id' and a.attnum > 0 and not a.attisdropped)
        then 'id' else 'ctid' end;

      v_parts := v_parts || format(
        'select %L as k, coalesce((select jsonb_agg(to_jsonb(x)) from '
        '(select * from public.%I t where t.company_id = $1 '
        'order by %s limit %s offset %s) x), ''[]''::jsonb) as v',
        v_rec.table_name, v_rec.table_name, v_order_col, p_limit, p_offset);
      v_counts := v_counts || format(
        'select %L as k, to_jsonb((select count(*) from '
        '(select 1 from public.%I t where t.company_id = $1 '
        'limit %s offset %s) s)) as v',
        v_rec.table_name, v_rec.table_name, p_limit, p_offset);
    else
      v_parts := v_parts || format(
        'select %L as k, coalesce((select jsonb_agg(to_jsonb(t)) from public.%I t '
        'where t.company_id = $1), ''[]''::jsonb) as v',
        v_rec.table_name, v_rec.table_name);
      v_counts := v_counts || format(
        'select %L as k, to_jsonb((select count(*) from public.%I t where t.company_id = $1)) as v',
        v_rec.table_name, v_rec.table_name);
    end if;
  end loop;

  -- مراسي مطابقة، بتتحسب من نفس البيان عشان الاسترجاع يتحقق بالحساب مش بالثقة.
  if to_regclass('public.stock_movements') is not null then
    v_fp := v_fp ||
      ('select ''stock_movements'' as k, (select jsonb_build_object(''rows'', count(*), '
      '''quantity'', coalesce(sum(m.quantity), 0), '
      '''pairs'', count(distinct (m.branch_id, m.product_id)))
        from public.stock_movements m where m.company_id = $1) as v')::text;
  end if;
  if to_regclass('public.sales') is not null then
    v_fp := v_fp ||
      ('select ''sales'' as k, (select jsonb_build_object(''rows'', count(*), '
      '''total'', coalesce(sum(s.total), 0), '
      '''paid'', coalesce(sum(s.paid_amount), 0))
        from public.sales s where s.company_id = $1) as v')::text;
  end if;
  if to_regclass('public.customers') is not null then
    v_fp := v_fp ||
      ('select ''customers'' as k, (select jsonb_build_object(''rows'', count(*), '
      '''balance'', coalesce(sum(c.balance), 0))
        from public.customers c where c.company_id = $1) as v')::text;
  end if;
  if to_regclass('public.cash_transactions') is not null then
    v_fp := v_fp ||
      ('select ''cash_transactions'' as k, (select jsonb_build_object(''rows'', count(*), '
      '''amount'', coalesce(sum(c.amount), 0))
        from public.cash_transactions c where c.company_id = $1) as v')::text;
  end if;

  -- jsonb_build_object بتاخد 50 زوج كحد أقصى، والتغطية بتكبر. فكل جدول
  -- صف (k, v) والجمع بـjsonb_object_agg.
  execute format(
    'select jsonb_build_object('
      '''tables'', coalesce((select jsonb_object_agg(k, v) from (%s) x), ''{}''::jsonb), '
      '''row_counts'', coalesce((select jsonb_object_agg(k, v) from (%s) y), ''{}''::jsonb), '
      '''fingerprint'', coalesce((select jsonb_object_agg(k, v) from (%s) z), ''{}''::jsonb))',
    array_to_string(v_parts, ' union all '),
    array_to_string(v_counts, ' union all '),
    array_to_string(v_fp, ' union all '))
    into v_result
    using p_company_id;

  -- في وضع الدفعات الـmanifest بيتبني في التطبيق من plan + الدفعات، عشان
  -- كل نداء يفضل تحت مهلة القاعدة.
  if p_tables is not null then
    return jsonb_build_object(
      'tables', v_result -> 'tables',
      'row_counts', v_result -> 'row_counts',
      'fingerprint', v_result -> 'fingerprint');
  end if;

  return jsonb_build_object(
    'manifest', jsonb_build_object(
      'format_version', 2,
      'coverage_version', 1,
      'coverage_source', 'catalog',
      'mode', 'single-statement',
      'company_id', p_company_id,
      'company_name', v_name,
      'exported_at', now(),
      'tables', to_jsonb(v_tables),
      'row_counts', v_result -> 'row_counts',
      'fingerprint', v_result -> 'fingerprint',
      'skipped_tables', v_skipped,
      'gap_tables', v_gaps,
      'unregistered_tables', '[]'::jsonb),
    'tables', v_result -> 'tables');
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_plan(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_rows  jsonb := '[]'::jsonb;
  v_skip  jsonb := '{}'::jsonb;
  v_gaps  jsonb := '{}'::jsonb;
  v_rec   record;
  v_n     bigint;
  v_name  text;
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'النسخة الاحتياطية الكاملة للمالك بس' using errcode = '42501';
  end if;

  perform set_config('statement_timeout', '300s', true);

  select c.name into v_name from public.companies c where c.id = p_company_id;
  if v_name is null then
    raise exception 'company not found' using errcode = '22023';
  end if;

  for v_rec in select * from public.backup_company_tables() order by table_name
  loop
    if v_rec.role in ('derived', 'excluded') then
      v_skip := v_skip || jsonb_build_object(v_rec.table_name, v_rec.reason);
      continue;
    end if;

    if to_regclass('public.' || v_rec.table_name) is null then
      v_gaps := v_gaps || jsonb_build_object(
        v_rec.table_name, 'الجدول مش موجود في القاعدة دي');
      continue;
    end if;

    if v_rec.role = 'tenant' then
      v_n := case when exists (
        select 1 from public.companies c where c.id = p_company_id) then 1 else 0 end;
    elsif v_rec.role = 'indirect' then
      execute format(
        'select count(*) from public.%I t where t.%I in '
        '(select p.id from public.%I p where p.company_id = $1)',
        v_rec.table_name, v_rec.child_column, v_rec.parent_table)
        into v_n using p_company_id;
    else
      execute format('select count(*) from public.%I where company_id = $1',
                     v_rec.table_name)
        into v_n using p_company_id;
    end if;

    v_rows := v_rows || jsonb_build_object(
      'table', v_rec.table_name, 'role', v_rec.role, 'rows', v_n);
  end loop;

  return jsonb_build_object(
    'company_id',     p_company_id,
    'company_name',   v_name,
    'tables',         v_rows,
    'total_rows',     (select coalesce(sum((x ->> 'rows')::bigint), 0)
                         from jsonb_array_elements(v_rows) x),
    'skipped_tables', v_skip,
    'gap_tables',     v_gaps);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore(p_company_id uuid, p_payload jsonb, p_debug boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_rec      record;
  v_edge     record;
  v_missing  text[] := array[]::text[];
  v_extra    text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_left     text[] := array[]::text[];
  v_order    text[] := array[]::text[];
  v_cyclic   text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_disabled text[] := array[]::text[];
  v_deferred text[] := array[]::text[];
  v_col_type text;
  v_last_err text := '';
  v_done     text[] := array[]::text[];
  v_try      int;
  v_try_map  jsonb := '{}'::jsonb;
  v_attempts int := 0;
  v_t        text;
  v_tg       text;
  v_tg_list  text;
  v_col      text;
  v_cols     text;
  v_progress boolean;
  v_broke    boolean;
  v_guard    int := 0;
  v_defer    jsonb  := '{}'::jsonb;
  v_nodefer  jsonb  := '{}'::jsonb;
  v_tbl_ts   timestamptz := clock_timestamp();
  v_count    int;
  v_inserted jsonb  := '{}'::jsonb;
  v_file_co  text;
  v_profile  jsonb;
  v_t0       timestamptz := clock_timestamp();
  v_ts       timestamptz := clock_timestamp();
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  perform set_config('statement_timeout', '300s', true);

  v_file_co := p_payload -> 'manifest' ->> 'company_id';
  if v_file_co is null or v_file_co <> p_company_id::text then
    raise exception 'النسخة دي مش للشركة دي (%)',
      coalesce(v_file_co, 'فاضي') using errcode = '22023';
  end if;

  -- كل جدول شركة لازم يكون في الملف.
  select coalesce(array_agg(t.table_name order by t.table_name), array[]::text[])
    into v_missing
    from public.backup_company_tables() t
   where t.role not in ('derived', 'excluded')
     and not (coalesce(p_payload -> 'tables', '{}'::jsonb) ? t.table_name);

  if array_length(v_missing, 1) > 0 then
    raise exception 'النسخة ناقصة جداول: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  select coalesce(array_agg(k order by k), array[]::text[]) into v_extra
    from jsonb_object_keys(coalesce(p_payload -> 'tables', '{}'::jsonb)) as k
   where not exists (
     select 1 from public.backup_company_tables() t where t.table_name = k);

  select coalesce(array_agg(distinct t.table_name order by t.table_name),
                  array[]::text[])
    into v_tables
    from public.backup_company_tables() t where t.role in ('source', 'indirect');

  -- أعمدة ممنوع تأجيلها: تأجيلها بيصفّر العمود، وده بيكسر قيد بدل ما يصلّحه.
  --   1. عمود FK داخل unique index شرطه «<العمود> is null» — تصفيره بيدخّل
  --      صفوف زيادة في الفهرس فتصطدم بأصلها (gl_journal_entries.reversal_of:
  --      الفهرس الجزئي بيستثني صفوف العكس بـ«reversal_of is null»، فتصفير
  --      العمود كان بيدخّل العكس والقيد يشتكي duplicate key).
  --   2. عمود FK داخل تعبير فريد زي COALESCE(عمود, sentinel) — تصفيره
  --      بيجمّع صفوف مختلفة على نفس القيمة (rep_target_settings.sales_rep_id).
  -- ملاحظة: تصفير عمود FK بيشاور على نفس الجدول آمن (العمود مش في الفهرس)،
  -- فبيتأجل عادي وترجع قيمته في مرحلة التحديث المؤجل.
  select coalesce(jsonb_object_agg(x.tbl, x.cols), '{}'::jsonb) into v_nodefer
    from (
      select c.conrelid::regclass::text as tbl,
             array_agg(distinct a.attname) as cols
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_tables)
         and exists (
             select 1 from pg_index i
              where i.indrelid = c.conrelid
                and i.indisunique
                and (
                  (i.indpred is not null
                   and pg_get_expr(i.indpred, i.indrelid)
                       ~* ('\m' || a.attname || '\M\s+IS\s+NULL'))
                  or (i.indexprs is not null
                      and pg_get_expr(i.indexprs, i.indrelid)
                          ~* ('\m' || a.attname || '\M'))
                )
         )
       group by 1
    ) x;

  if p_debug and v_nodefer <> '{}'::jsonb then
    raise notice 'no-defer columns: %', v_nodefer;
  end if;

  -- triggers المستخدم بتتوقف مرة واحدة على كل الجداول: من غير كده كل دفعة
  -- بتولّد حركة خزنة وإشعار من جديد، والأرصدة تتعدّل مرتين. قيود المفاتيح
  -- الأجنبية **مش** triggers من نوع user، فبتفضل شغالة — عشان كده المسح
  -- والإدخال بيمشوا بترتيب التبعية اللي بيتحسب تحت.
  foreach v_t in array v_tables loop
    execute format('alter table public.%I disable trigger user', v_t);
    v_disabled := v_disabled || v_t;
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances disable trigger user';
  end if;

  -- (أ) المسح: المستندات قبل الأساسيات. المحاولة بتتكرر، والجدول اللي عليه
  --     طفل لسه موجود بيتأجل للدورة اللي بعدها.
  if to_regclass('public.inventory_balances') is not null then
    delete from public.inventory_balances where company_id = p_company_id;
  end if;

  v_left := v_tables;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 200 then
      raise exception 'المسح مش بيتقدم بعد 200 دورة. الجداول الفاضلة: %',
        array_to_string(v_left, ', ') using errcode = '23503';
    end if;
    v_progress := false;
    v_pass := v_left;
    foreach v_t in array v_pass loop
      begin
        if exists (select 1 from public.backup_company_tables() b
                    where b.table_name = v_t and b.role = 'indirect') then
          select * into v_rec from public.backup_company_tables() b
           where b.table_name = v_t;
          execute format(
            'delete from public.%I t where t.%I in '
            '(select p.id from public.%I p where p.company_id = $1)',
            v_t, v_rec.child_column, v_rec.parent_table)
            using p_company_id;
        else
          execute format('delete from public.%I where company_id = $1', v_t)
            using p_company_id;
        end if;
        v_left := array_remove(v_left, v_t);
        v_progress := true;
      exception when integrity_constraint_violation then
        -- لسه فيه صف تابع، أو قيد ON DELETE SET NULL بيحاول يفضي عمود
        -- NOT NULL أو عمود عليه CHECK (زي warehouses.sales_rep_id).
        -- الجدول بيتأجل للدورة اللي بعدها.
        null;
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;

    if not v_progress then
      -- دورة حقيقية: بنفكها بصف عمود اختياري (nullable) بيشاور على جدول لسه
      -- موجود. الحالة المعروفة: sales_reps.warehouse_id ↔ warehouses.sales_rep_id.
      v_broke := false;
      for v_edge in
        select c.conrelid::regclass::text as child, a.attname as col
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_left)
           and c.confrelid::regclass::text = any (v_left)
           and not exists (
             select 1 from pg_constraint cc
              where cc.conrelid = c.conrelid
                and cc.contype = 'c'
                and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
      loop
        begin
          execute format('update public.%I set %I = null where company_id = $1',
                         v_edge.child, v_edge.col)
            using p_company_id;
          v_broke := true;
        exception when others then
          null;  -- زي قيد بيقول إن العمود ما ينفعش يكون null
        end;
      end loop;

      if not v_broke then
        raise exception 'دورة تبعية مش قابلة للكسر: %',
          array_to_string(v_left, ', ') using errcode = '23503';
      end if;
    end if;
  end loop;

  if p_debug then
    raise notice 'restore: delete phase % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();


  if p_debug then
    raise notice 'restore: delete loop done, tables %', array_length(v_tables, 1);
  end if;

  -- (أ-٢) مسحة تحقق: أي صف فضل بعد المسح بيتشال بتفريغ أعمدة self-FK الأول،
  -- ولو فضل برضه بنرفض — الاستمرار معناه مفاتيح مكررة عند الإدخال.
  declare
    v_n bigint;
    v_selfcol text;
  begin
    foreach v_t in array v_tables loop
      if exists (select 1 from public.backup_company_tables() b
                  where b.table_name = v_t and b.role = 'indirect') then
        select * into v_rec from public.backup_company_tables() b
         where b.table_name = v_t;
        execute format(
          'select count(*) from public.%I t where t.%I in '
          '(select p.id from public.%I p where p.company_id = $1)',
          v_t, v_rec.child_column, v_rec.parent_table)
          into v_n using p_company_id;
      else
        execute format('select count(*) from public.%I where company_id = $1', v_t)
          into v_n using p_company_id;
      end if;

      continue when v_n = 0;

      if p_debug then
        raise notice 'leftover after delete: % = %', v_t, v_n;
      end if;

      -- تفريغ أي عمود self-FK اختياري قبل المحاولة التانية.
      for v_selfcol in
        select a.attname
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and c.conrelid = c.confrelid
           and c.conrelid::regclass::text = v_t
           and not a.attnotnull
      loop
        begin
          execute format('update public.%I set %I = null where company_id = $1',
                         v_t, v_selfcol)
            using p_company_id;
        exception when others then null;
        end;
      end loop;

      begin
        if exists (select 1 from public.backup_company_tables() b
                    where b.table_name = v_t and b.role = 'indirect') then
          select * into v_rec from public.backup_company_tables() b
           where b.table_name = v_t;
          execute format(
            'delete from public.%I t where t.%I in '
            '(select p.id from public.%I p where p.company_id = $1)',
            v_t, v_rec.child_column, v_rec.parent_table)
            using p_company_id;
        else
          execute format('delete from public.%I where company_id = $1', v_t)
            using p_company_id;
        end if;
      exception when others then null;
      end;

      if exists (select 1 from public.backup_company_tables() b
                  where b.table_name = v_t and b.role = 'indirect') then
        select * into v_rec from public.backup_company_tables() b
         where b.table_name = v_t;
        execute format(
          'select count(*) from public.%I t where t.%I in '
          '(select p.id from public.%I p where p.company_id = $1)',
          v_t, v_rec.child_column, v_rec.parent_table)
          into v_n using p_company_id;
      else
        execute format('select count(*) from public.%I where company_id = $1', v_t)
          into v_n using p_company_id;
      end if;
      if v_n > 0 then
        raise exception 'جدول ما اتمسحش (% صف): %', v_n, v_t
          using errcode = '23503';
      end if;
    end loop;
  end;

  -- (ب) الإدخال: الأساسيات قبل المستندات، وحركات المخزون آخر حاجة.
  -- ترتيب محسوب مرة واحدة: الأب قبل الابن.
  v_left := array_remove(v_tables, 'stock_movements');
  v_order := public.backup_table_order(v_left);

  -- جداول الدورات بتتعالج من الأول: أعمدة الربط الاختيارية بتتأجل قبل
  -- الإدخال، فالصف بيدخل من غير ما يحاول ويفشل. القيم بترجع بعد كل الجداول.
  v_cyclic := public.backup_cyclic_tables(v_left);
  if coalesce(array_length(v_cyclic, 1), 0) > 0 then
    for v_edge in
      select c.conrelid::regclass::text as child, a.attname as col
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_cyclic)
         and c.confrelid::regclass::text = any (v_cyclic)
         and not exists (
           select 1 from jsonb_array_elements_text(
                  coalesce(v_nodefer -> c.conrelid::regclass::text, '[]'::jsonb)) nd
            where nd = a.attname)
         and not exists (
           select 1 from pg_constraint cc
            where cc.conrelid = c.conrelid
              and cc.contype = 'c'
              and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
    loop
      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
      if p_debug then
        raise notice 'cycle: defer % . %', v_edge.child, v_edge.col;
      end if;
    end loop;
  end if;

  v_left := array[]::text[];
  v_guard := 0;
  while coalesce(array_length(v_order, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 200 then
      raise exception 'الإدخال مش بيتقدم بعد 200 دورة. الجداول الفاضلة: %',
        array_to_string(v_order, ', ') using errcode = '23503';
    end if;
    v_progress := false;
    v_pass := v_order;
    foreach v_t in array v_pass loop
      -- الجدول اللي دخل خلاص مايتحاولش تاني، مهما حصل في الترتيب.
      continue when v_t = any (v_done);

      v_attempts := v_attempts + 1;
      v_try := coalesce((v_try_map ->> v_t)::int, 0) + 1;
      v_try_map := jsonb_set(v_try_map, array[v_t], to_jsonb(v_try));
      if v_try > 2 then
        raise exception 'الجدول % اتحاول % مرات: %', v_t, v_try, v_last_err
          using errcode = '23503';
      end if;

      select coalesce(array_agg(x), array[]::text[]) into v_deferred
        from jsonb_array_elements_text(coalesce(v_defer -> v_t, '[]'::jsonb)) x;

      select string_agg(format('%I', a.attname), ', ' order by a.attnum)
        into v_cols
        from pg_attribute a
       where a.attrelid = ('public.' || v_t)::regclass
         and a.attnum > 0
         and not a.attisdropped
         and a.attname in (
           select jsonb_object_keys(
             coalesce(p_payload -> 'tables' -> v_t -> 0, '{}'::jsonb)))
         and not (a.attname = any (v_deferred));

      v_tbl_ts := clock_timestamp();
      begin
        if v_cols is null then
          v_order := array_remove(v_order, v_t);
          v_progress := true;
          continue;
        end if;

        execute format(
          'insert into public.%I (%s) select %s from '
          'jsonb_populate_recordset(null::public.%I, $1)',
          v_t, v_cols, v_cols, v_t)
          using coalesce(p_payload -> 'tables' -> v_t, '[]'::jsonb);
        get diagnostics v_count = row_count;
        v_inserted := v_inserted || jsonb_build_object(v_t, v_count);
        if p_debug and v_count > 0 then
          raise notice 'insert %: % rows % ms', v_t, v_count,
            round(extract(epoch from clock_timestamp() - v_tbl_ts) * 1000);
        end if;
        v_done := v_done || v_t;
        v_order := array_remove(v_order, v_t);
        v_progress := true;
      exception when integrity_constraint_violation then
        -- جدول في دورة أو قيد بيمنع الصف زي ما هو: بيروح لقايمة الإعادة.
        v_last_err := v_last_err || format('%s: %s; ', v_t, sqlerrm);
        if p_debug then
          raise notice 'insert % failed: %', v_t, sqlerrm;
        end if;
        v_left := v_left || v_t;
        v_order := array_remove(v_order, v_t);
      end;
    end loop;

    if coalesce(array_length(v_order, 1), 0) = 0
       and coalesce(array_length(v_left, 1), 0) > 0 then
      -- اللي فشل في الترتيب المحسوب بيرجع للدورة العادية بتاعة التأجيل.
      v_order := array(select x from unnest(v_left) as x where x <> all (v_done));
      v_left := array[]::text[];
    end if;

    exit when coalesce(array_length(v_order, 1), 0) = 0;

    if not v_progress then
      -- دورة في الإدخال: بنأجّل عمود اختياري (nullable) ونحدّثه بعدين.
      select c.conrelid::regclass::text as child, a.attname as col
        into v_edge
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_order)
         and c.confrelid::regclass::text = any (v_order)
         and not (coalesce(v_defer -> c.conrelid::regclass::text,
                           '[]'::jsonb) ? a.attname)
           and not exists (
             select 1 from jsonb_array_elements_text(
                    coalesce(v_nodefer -> c.conrelid::regclass::text, '[]'::jsonb)) nd
              where nd = a.attname)
           and not exists (
             select 1 from pg_constraint cc
              where cc.conrelid = c.conrelid
                and cc.contype = 'c'
                and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
       order by (select count(*) from pg_constraint k
                  where k.conrelid = c.confrelid and k.contype = 'f') desc
       limit 1;

      if v_edge.child is null then
        raise exception 'دورة تبعية مش قابلة للتأجيل: %. الأخطاء: %',
          array_to_string(v_order, ', '), v_last_err using errcode = '23503';
      end if;

      -- الجدول الواحد ممكن يحتاج أكتر من عمود مؤجّل (الدورة الثلاثية
      -- warehouses ↔ sales_reps ↔ treasuries)، فبنجمع على المصفوفة.
      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
    end if;
  end loop;

  if p_debug then
    raise notice 'restore: insert phase % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- الأعمدة اللي اتأجلت بترجع لقيمها من الملف.
  for v_rec in select key as tbl, value as cols from jsonb_each(v_defer) loop
    for v_col in select jsonb_array_elements_text(v_rec.cols) loop
      -- النوع بيتقري من العمود نفسه، مش مفترض uuid.
      select format_type(a.atttypid, a.atttypmod) into v_col_type
        from pg_attribute a
       where a.attrelid = ('public.' || v_rec.tbl)::regclass
         and a.attname = v_col
         and a.attnum > 0 and not a.attisdropped;

      execute format(
        'update public.%I t set %I = (r ->> %L)::%s '
        'from jsonb_array_elements($1) r '
        'where t.id = (r ->> ''id'')::uuid',
        v_rec.tbl, v_col, v_col, coalesce(v_col_type, 'text'))
        using coalesce(p_payload -> 'tables' -> v_rec.tbl, '[]'::jsonb);
    end loop;
  end loop;

  if p_debug then
    raise notice 'restore: deferred updates % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- هوية الشركة: الحقول دي بس.
  v_profile := p_payload -> 'tables' -> 'companies' -> 0;
  if v_profile is not null then
    update public.companies c set
      name                = coalesce(v_profile ->> 'name', c.name),
      legal_name          = v_profile ->> 'legal_name',
      tax_number          = v_profile ->> 'tax_number',
      commercial_register = v_profile ->> 'commercial_register',
      phone               = v_profile ->> 'phone',
      email               = v_profile ->> 'email',
      address             = v_profile ->> 'address',
      currency            = coalesce(v_profile ->> 'currency', c.currency),
      timezone            = coalesce(v_profile ->> 'timezone', c.timezone),
      logo_url            = v_profile ->> 'logo_url',
      updated_at          = now()
     where c.id = p_company_id;
  end if;

  -- (د) حركات المخزون بالترتيب الزمني، وتريجر المخزون يبني الأرصدة زي أي
  --     حركة حقيقية. تنبيهات النواقص بتتوقف وقتها عشان الاسترجاع ما يبعتش
  --     إشعار لكل صنف تحت الحد.
  if 'stock_movements' = any (v_tables) then
    select string_agg(format('%I', a.attname), ', ' order by a.attnum)
      into v_cols
      from pg_attribute a
     where a.attrelid = 'public.stock_movements'::regclass
       and a.attnum > 0
       and not a.attisdropped
       and a.attname in (
         select jsonb_object_keys(
           coalesce(p_payload -> 'tables' -> 'stock_movements' -> 0,
                    '{}'::jsonb)));

    -- كل triggers الحركات بتتأكد إنها متوقفة قبل الإدخال، بالاسم الحقيقي من
    -- الكتالوج (اسم التريجر مش اسم الدالة: trg_stock_movements_apply بتشغّل
    -- apply_stock_movement). لو اشتغلت، كل حركة بتضيف على الأرصدة المسترجعة
    -- فبتتضاعف، وset_stock_movement_cost_from_average بيكتب unit_cost من
    -- المتوسط الحالي بدل القيمة المسترجعة.
    for v_tg in
      select t.tgname
        from pg_trigger t
       where t.tgrelid = 'public.stock_movements'::regclass
         and not t.tgisinternal
         and t.tgenabled <> 'D'
    loop
      execute format('alter table public.stock_movements disable trigger %I', v_tg);
    end loop;
    if to_regclass('public.inventory_balances') is not null then
      for v_tg in
        select t.tgname
          from pg_trigger t
         where t.tgrelid = 'public.inventory_balances'::regclass
           and not t.tgisinternal
           and t.tgenabled <> 'D'
      loop
        execute format('alter table public.inventory_balances disable trigger %I', v_tg);
      end loop;
    end if;

    if p_debug then
      select string_agg(format('%s=%s', t.tgname, t.tgenabled), ', ')
        into v_tg_list
        from pg_trigger t
       where t.tgrelid = 'public.stock_movements'::regclass
         and not t.tgisinternal;
      raise notice 'stock_movements triggers before insert: % (D = متوقف)',
        coalesce(v_tg_list, '(none)');
    end if;

    execute format(
      'insert into public.stock_movements (%s) select %s from '
      'jsonb_populate_recordset(null::public.stock_movements, $1) '
      'order by created_at nulls last',
      v_cols, v_cols)
      using coalesce(p_payload -> 'tables' -> 'stock_movements', '[]'::jsonb);
    get diagnostics v_count = row_count;
    v_inserted := v_inserted || jsonb_build_object('stock_movements', v_count);

    -- الأرصدة بترجع من الملف زي ما هي (مش بتتحسب): average_cost بيتحسب
    -- لحظة كل حركة، فأي إعادة حساب بترتيب تاني بتدي رقم مختلف. التريجر
    -- بيفضل متوقف وقت إدخال الحركات عشان ما يعدّل الأرصدة المسترجعة.

  end if;

  if p_debug then
    raise notice 'restore: stock movements % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- (هـ) أرصدة العملاء من المستندات، مش من العمود المنسوخ.
  update public.customers c
     set balance = public.customer_balance_expected(c.id)
   where c.company_id = p_company_id;

  if p_debug then
    raise notice 'restore: customer balances % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;

  -- (و) الـtriggers ترجع آخر حاجة، بعد كل الكتابة. أي تريجر يشتغل قبل كده
  --     بيعدّل الأرصدة أو المستندات المسترجعة (ده اللي ضاعف quantity_on_hand).
  foreach v_t in array v_disabled loop
    execute format('alter table public.%I enable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances enable trigger user';
  end if;

  if p_debug then
    raise notice 'restore: TOTAL % ms', round(extract(epoch from clock_timestamp() - v_t0) * 1000);
  end if;

  return jsonb_build_object(
    'company_id', p_company_id,
    'inserted',   v_inserted,
    'deferred_columns', v_defer,
    'extra_tables_in_file', to_jsonb(v_extra));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_apply(p_job_id uuid, p_debug boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job      record;
  v_rec      record;
  v_edge     record;
  v_tables   text[] := array[]::text[];
  v_del      text[];
  v_ins      text[];
  v_left     text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_t        text;
  v_col      text;
  v_cols     text;
  v_col_type text;
  v_deferred text[] := array[]::text[];
  v_defer    jsonb := '{}'::jsonb;
  v_nodefer  jsonb := '{}'::jsonb;
  v_count    int;
  v_applied  jsonb := '{}'::jsonb;
  v_mismatch jsonb := '{}'::jsonb;
  v_actual   bigint;
  v_n        int;
  v_guard    int := 0;
  v_progress boolean;
  v_broke    boolean;
  v_ts       timestamptz := clock_timestamp();
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.phase <> 'ready' then
    raise exception 'الاسترجاع مش جاهز للتنفيذ (%)', v_job.phase
      using errcode = '22023';
  end if;

  -- قفل على الشركة: استرجاع واحد بس في نفس الوقت.
  if not pg_try_advisory_xact_lock(hashtext('backup_restore:' || v_job.company_id::text)) then
    raise exception 'فيه تنفيذ شغال على الشركة دي' using errcode = '22023';
  end if;

  v_tables := v_job.tables_total;
  v_defer  := coalesce(v_job.defer, '{}'::jsonb);

  update public.backup_restore_jobs j
     set phase = 'applying', updated_at = now()
   where j.id = p_job_id;

  -- (1) التريجرات تتوقف لكل مدة المعاملة.
  foreach v_t in array v_tables loop
    execute format('alter table public.%I disable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances disable trigger user';
  end if;

  -- (2) المسح: الأبناء قبل الآباء، والدورات بتتفك بعمود اختياري.
  v_del := public.backup_delete_order(v_tables);
  v_left := v_del;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 200 then
      raise exception 'المسح مش بيتقدم بعد 200 دورة: %',
        array_to_string(v_left, ', ') using errcode = '23503';
    end if;
    v_progress := false;
    v_pass := v_left;
    foreach v_t in array v_pass loop
      begin
        if exists (select 1 from public.backup_company_tables() b
                    where b.table_name = v_t and b.role = 'indirect') then
          select * into v_rec from public.backup_company_tables() b
           where b.table_name = v_t;
          execute format(
            'delete from public.%I t where t.%I in '
            '(select p.id from public.%I p where p.company_id = $1)',
            v_t, v_rec.child_column, v_rec.parent_table)
            using v_job.company_id;
        else
          execute format('delete from public.%I where company_id = $1', v_t)
            using v_job.company_id;
        end if;
        v_left := array_remove(v_left, v_t);
        v_progress := true;
      exception when integrity_constraint_violation then
        null;
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;

    if not v_progress then
      v_broke := false;
      for v_edge in
        select c.conrelid::regclass::text as child, a.attname as col
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_left)
           and not exists (
             select 1 from pg_constraint cc
              where cc.conrelid = c.conrelid
                and cc.contype = 'c'
                and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
      loop
        begin
          execute format('update public.%I set %I = null where company_id = $1',
                         v_edge.child, v_edge.col)
            using v_job.company_id;
          v_broke := true;
        exception when others then null;
        end;
      end loop;

      if not v_broke then
        raise exception 'دورة تبعية مش قابلة للكسر في المسح: %',
          array_to_string(v_left, ', ') using errcode = '23503';
      end if;
    end if;
  end loop;

  if p_debug then
    raise notice 'apply: delete % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- (3) الإدخال من الـstaging: الأب قبل الابن، والأعمدة المؤجلة بتتخطى.
  select coalesce(jsonb_object_agg(x.tbl, x.cols), '{}'::jsonb) into v_nodefer
    from (
      select c.conrelid::regclass::text as tbl,
             array_agg(distinct a.attname) as cols
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_tables)
         and exists (
           select 1 from pg_index i
            where i.indrelid = c.conrelid
              and i.indisunique
              and (
                (i.indpred is not null
                 and pg_get_expr(i.indpred, i.indrelid)
                     ~* ('\m' || a.attname || '\M\s+IS\s+NULL'))
                or (i.indexprs is not null
                    and pg_get_expr(i.indexprs, i.indrelid)
                        ~* ('\m' || a.attname || '\M'))
              )
         )
       group by 1
    ) x;

  v_ins := public.backup_table_order(v_tables);
  v_left := v_ins;
  v_guard := 0;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 60 then
      raise exception 'الإدخال مش بيتقدم: %',
        array_to_string(v_left, ', ') using errcode = '23503';
    end if;
    v_progress := false;
    v_pass := v_left;
    foreach v_t in array v_pass loop
      select coalesce(array_agg(x), array[]::text[]) into v_deferred
        from jsonb_array_elements_text(coalesce(v_defer -> v_t, '[]'::jsonb)) x;

      select string_agg(format('%I', a.attname), ', ' order by a.attnum)
        into v_cols
        from pg_attribute a
       where a.attrelid = ('public.' || v_t)::regclass
         and a.attnum > 0
         and not a.attisdropped
         and a.attname in (
           select jsonb_object_keys(
             coalesce((select s.data from public.backup_stage_rows s
                        where s.job_id = p_job_id and s.table_name = v_t
                        order by s.row_no limit 1), '{}'::jsonb)))
         and not (a.attname = any (v_deferred));

      begin
        if v_cols is null then
          v_left := array_remove(v_left, v_t);
          v_applied := v_applied || jsonb_build_object(v_t, 0);
          v_progress := true;
          continue;
        end if;

        execute format(
          'insert into public.%I (%s) '
          'select %s from jsonb_populate_recordset(null::public.%I, '
          '(select coalesce(jsonb_agg(s.data order by s.row_no), ''[]''::jsonb) '
          '   from public.backup_stage_rows s '
          '  where s.job_id = $1 and s.table_name = $2))',
          v_t, v_cols, v_cols, v_t)
          using p_job_id, v_t;
        get diagnostics v_count = row_count;
        v_applied := v_applied || jsonb_build_object(v_t, v_count);
        v_left := array_remove(v_left, v_t);
        v_progress := true;
        if p_debug then
          raise notice 'apply insert %: % rows', v_t, v_count;
        end if;
      exception when integrity_constraint_violation then
        if p_debug then
          raise notice 'apply insert % failed: %', v_t, sqlerrm;
        end if;
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;

    if not v_progress then
      -- دورة: نأجّل عمود اختياري واحد ونعيد.
      select c.conrelid::regclass::text as child, a.attname as col
        into v_edge
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_left)
         and c.confrelid::regclass::text = any (v_tables)
         and not (coalesce(v_defer -> c.conrelid::regclass::text,
                           '[]'::jsonb) ? a.attname)
         and not exists (
           select 1 from jsonb_array_elements_text(
                  coalesce(v_nodefer -> c.conrelid::regclass::text, '[]'::jsonb)) nd
            where nd = a.attname)
         and not exists (
           select 1 from pg_constraint cc
            where cc.conrelid = c.conrelid
              and cc.contype = 'c'
              and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
       order by (select count(*) from pg_constraint k
                  where k.conrelid = c.confrelid and k.contype = 'f') desc
       limit 1;

      if v_edge.child is null then
        raise exception 'دورة تبعية مش قابلة للتأجيل: %',
          array_to_string(v_left, ', ') using errcode = '23503';
      end if;

      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
    end if;
  end loop;

  if p_debug then
    raise notice 'apply: insert % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- (4) الأعمدة المؤجلة بترجع من الـstaging.
  for v_rec in select key as tbl, value as cols from jsonb_each(v_defer) loop
    for v_col in select jsonb_array_elements_text(v_rec.cols) loop
      select format_type(a.atttypid, a.atttypmod) into v_col_type
        from pg_attribute a
       where a.attrelid = ('public.' || v_rec.tbl)::regclass
         and a.attname = v_col
         and a.attnum > 0 and not a.attisdropped;

      execute format(
        'update public.%I t set %I = (r.data ->> %L)::%s '
        'from public.backup_stage_rows r '
        'where r.job_id = $1 and r.table_name = $2 '
        '  and t.id = (r.data ->> ''id'')::uuid',
        v_rec.tbl, v_col, v_col, coalesce(v_col_type, 'text'))
        using p_job_id, v_rec.tbl;
    end loop;
  end loop;

  -- (5) هوية الشركة من صف الشركة في الـstaging.
  select s.data into v_rec
    from public.backup_stage_rows s
   where s.job_id = p_job_id and s.table_name = 'companies'
   order by s.row_no limit 1;
  if v_rec.data is not null then
    update public.companies c set
      name                = coalesce(v_rec.data ->> 'name', c.name),
      legal_name          = v_rec.data ->> 'legal_name',
      tax_number          = v_rec.data ->> 'tax_number',
      commercial_register = v_rec.data ->> 'commercial_register',
      phone               = v_rec.data ->> 'phone',
      email               = v_rec.data ->> 'email',
      address             = v_rec.data ->> 'address',
      currency            = coalesce(v_rec.data ->> 'currency', c.currency),
      timezone            = coalesce(v_rec.data ->> 'timezone', c.timezone),
      logo_url            = v_rec.data ->> 'logo_url',
      updated_at          = now()
     where c.id = v_job.company_id;
  end if;

  -- (6) أرصدة العملاء من المستندات.
  if to_regclass('public.customers') is not null then
    update public.customers c
       set balance = public.customer_balance_expected(c.id)
     where c.company_id = v_job.company_id;
  end if;

  -- (7) مطابقة الأعداد مع الملف.
  for v_rec in
    select key as tbl, value as cnt
      from jsonb_each(coalesce(v_job.row_counts, '{}'::jsonb))
  loop
    continue when to_regclass('public.' || v_rec.tbl) is null;
    select * into v_edge from public.backup_company_tables() b
     where b.table_name = v_rec.tbl;
    continue when not found;

    if v_edge.role = 'tenant' then
      execute format('select count(*) from public.%I where id = $1', v_rec.tbl)
        into v_actual using v_job.company_id;
    elsif v_edge.role = 'indirect' then
      execute format(
        'select count(*) from public.%I t where t.%I in '
        '(select p.id from public.%I p where p.company_id = $1)',
        v_rec.tbl, v_edge.child_column, v_edge.parent_table)
        into v_actual using v_job.company_id;
    else
      execute format('select count(*) from public.%I where company_id = $1', v_rec.tbl)
        into v_actual using v_job.company_id;
    end if;

    if v_actual <> (v_rec.cnt)::bigint then
      v_mismatch := v_mismatch || jsonb_build_object(v_rec.tbl,
        jsonb_build_object('file', (v_rec.cnt)::bigint, 'db', v_actual));
    end if;
  end loop;

  if v_mismatch <> '{}'::jsonb then
    raise exception 'أعداد مش مطابقة: %', v_mismatch::text using errcode = '23503';
  end if;

  -- (8) التريجرات ترجع، والـstaging بيتـمسح.
  foreach v_t in array v_tables loop
    execute format('alter table public.%I enable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances enable trigger user';
  end if;

  delete from public.backup_stage_rows s where s.job_id = p_job_id;

  update public.backup_restore_jobs j
     set phase = 'done', status = 'done', error = null,
         applied_at = now(), applied_rows = v_applied, updated_at = now()
   where j.id = p_job_id;

  if p_debug then
    raise notice 'apply: total % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;

  return jsonb_build_object(
    'job_id', p_job_id,
    'phase',  'done',
    'applied', v_applied);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_apply_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job  uuid;
  v_res  jsonb;
begin
  select j.id into v_job
    from public.backup_restore_jobs j
   where j.phase = 'ready' and j.status = 'running'
   order by j.started_at
   limit 1
   for update skip locked;

  if v_job is null then
    -- تنظيف: staging أقدم من 24 ساعة لاسترجاع مش ناجح.
    delete from public.backup_stage_rows s
     using public.backup_restore_jobs j
     where s.job_id = j.id
       and j.phase in ('uploading', 'failed', 'canceled')
       and j.started_at < now() - interval '24 hours';
    return jsonb_build_object('job_id', null, 'phase', 'idle');
  end if;

  begin
    v_res := public.company_backup_restore_apply(v_job, false);
  exception when others then
    -- الـapply اترولباك بالكامل؛ بنسجل الفشل في معاملة فرعية منفصلة.
    update public.backup_restore_jobs j
       set phase = 'failed', status = 'failed',
           error = sqlerrm, updated_at = now()
     where j.id = v_job;
    return jsonb_build_object('job_id', v_job, 'phase', 'failed', 'error', sqlerrm);
  end;

  return v_res;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_begin(p_company_id uuid, p_manifest jsonb, p_debug boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_edge     record;
  v_missing  text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_t        text;
  v_job      uuid;
  v_order    text[];
  v_del      text[];
  v_old      record;
  v_cyclic   text[] := array[]::text[];
  v_nodefer  jsonb := '{}'::jsonb;
  v_defer    jsonb := '{}'::jsonb;
  v_uid      uuid := auth.uid();
  v_ts       timestamptz := clock_timestamp();
begin
  -- المالك بس. ولو company_members نفسها ناقصة من استرجاع سابق اتقطع،
  -- صاحب الاسترجاع اللي قبله يقدر يكمّل — وإلا الشركة بتقفل على نفسها.
  if not public.has_company_role(p_company_id, array['owner'])
     and not exists (
       select 1 from public.backup_restore_jobs j
        where j.company_id = p_company_id
          and j.owner_id = auth.uid()
          and j.owner_id is not null) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  if coalesce(p_manifest ->> 'company_id', '') <> p_company_id::text then
    raise exception 'النسخة دي مش للشركة دي (%)',
      coalesce(p_manifest ->> 'company_id', 'فاضي') using errcode = '22023';
  end if;

  select coalesce(array_agg(t.table_name order by t.table_name), array[]::text[])
    into v_missing
    from public.backup_company_tables() t
   where t.role not in ('derived', 'excluded')
     and not (coalesce(p_manifest -> 'tables', '[]'::jsonb) ? t.table_name);

  if array_length(v_missing, 1) > 0 then
    raise exception 'النسخة ناقصة جداول: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  select coalesce(array_agg(distinct t.table_name), array[]::text[])
    into v_tables
    from public.backup_company_tables() t
   where t.role in ('source', 'indirect');

  -- استرجاع سابق سايب job مفتوح: تريجراته لازم ترجع قبل أي حاجة.
  for v_old in
    select j.id from public.backup_restore_jobs j
     where j.company_id = p_company_id and j.status = 'running'
  loop
    update public.backup_restore_jobs j
       set status = 'failed', updated_at = now(),
           error = coalesce(j.error, 'اتفتح استرجاع جديد')
     where j.id = v_old.id;
  end loop;
  perform public.backup_restore_triggers_on();

  -- تريجرات المستخدم بتتوقف لكل مدة الاسترجاع (بترجع في finish).
  foreach v_t in array v_tables loop
    execute format('alter table public.%I disable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances disable trigger user';
  end if;

  -- أعمدة ممنوع تأجيلها: تصفيرها بيكسر unique index بدل ما يصلّحه
  -- (شرط الفهرس «<العمود> is null» أو تعبير فريد زي COALESCE).
  select coalesce(jsonb_object_agg(x.tbl, x.cols), '{}'::jsonb) into v_nodefer
    from (
      select c.conrelid::regclass::text as tbl,
             array_agg(distinct a.attname) as cols
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_tables)
         and exists (
           select 1 from pg_index i
            where i.indrelid = c.conrelid
              and i.indisunique
              and (
                (i.indpred is not null
                 and pg_get_expr(i.indpred, i.indrelid)
                     ~* ('\m' || a.attname || '\M\s+IS\s+NULL'))
                or (i.indexprs is not null
                    and pg_get_expr(i.indexprs, i.indrelid)
                        ~* ('\m' || a.attname || '\M'))
              )
         )
       group by 1
    ) x;

  -- التأجيل بيتحسب على **كل** جداول الاسترجاع، مش على جداول النداء: دورة
  -- زي sales_reps ↔ warehouses بتتقطع لو الجدولين في نداءين مختلفين، لأن
  -- العمود لازم يتأجل قبل ما الجدول يتدخل من الأول.
  v_cyclic := public.backup_cyclic_tables(v_tables);
  if coalesce(array_length(v_cyclic, 1), 0) > 0 then
    for v_edge in
      select c.conrelid::regclass::text as child, a.attname as col
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_cyclic)
         and c.confrelid::regclass::text = any (v_cyclic)
         and not exists (
           select 1 from jsonb_array_elements_text(
                  coalesce(v_nodefer -> c.conrelid::regclass::text, '[]'::jsonb)) nd
            where nd = a.attname)
         and not exists (
           select 1 from pg_constraint cc
            where cc.conrelid = c.conrelid
              and cc.contype = 'c'
              and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
    loop
      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
      if p_debug then
        raise notice 'begin: defer % . %', v_edge.child, v_edge.col;
      end if;
    end loop;
  end if;

  v_order := public.backup_table_order(v_tables);
  -- المسح بترتيب محسوب من الـFK: الأبناء قبل الآباء.
  v_del := public.backup_delete_order(v_tables);

  insert into public.backup_restore_jobs (company_id, owner_id, created_by,
                                          tables_total, row_counts, defer, stats)
  values (p_company_id, v_uid, v_uid, v_tables,
          coalesce(p_manifest -> 'row_counts', '{}'::jsonb), v_defer,
          jsonb_build_object('began_at', now()))
  returning id into v_job;

  if p_debug then
    raise notice 'restore begin: % ms, tables %, defer %',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000),
      array_length(v_tables, 1), v_defer;
  end if;

  return jsonb_build_object(
    'job_id',       v_job,
    'company_id',   p_company_id,
    'tables',       to_jsonb(v_order),
    'delete_order', to_jsonb(v_del),
    'deferred',     v_defer,
    'row_counts',   coalesce(p_manifest -> 'row_counts', '{}'::jsonb),
    'ms',           round(extract(epoch from clock_timestamp() - v_ts) * 1000));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_cancel(p_job_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job record;
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.phase = 'applying' then
    raise exception 'الاسترجاع بيتنفذ دلوقتي، ما ينفعش يتلغي' using errcode = '22023';
  end if;

  delete from public.backup_stage_rows s where s.job_id = p_job_id;

  update public.backup_restore_jobs j
     set phase = case when j.phase in ('uploading', 'ready') then 'canceled' else j.phase end,
         status = case when j.status = 'running' and j.phase in ('uploading', 'ready')
                       then 'canceled' else j.status end,
         updated_at = now()
   where j.id = p_job_id;

  return jsonb_build_object('job_id', p_job_id,
    'phase', case when v_job.phase in ('uploading', 'ready') then 'canceled' else v_job.phase end);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_chunk(p_job_id uuid, p_tables jsonb, p_company_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT NULL::integer, p_debug boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job      record;
  v_edge     record;
  v_tables   text[] := array[]::text[];
  v_left     text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_order    text[] := array[]::text[];
  v_done     text[] := array[]::text[];
  v_pending  text[] := array[]::text[];
  v_deferred text[] := array[]::text[];
  v_t        text;
  v_col      text;
  v_cols     text;
  v_vals     jsonb;
  v_count    int;
  v_sofar    int;
  v_expected int;
  v_guard    int := 0;
  v_progress boolean;
  v_slice    boolean := p_limit is not null;
  v_inserted jsonb := '{}'::jsonb;
  v_defer    jsonb := '{}'::jsonb;
  v_nodefer  jsonb := '{}'::jsonb;
  v_last_err text := '';
  v_profile  jsonb;
  v_tbl_ts   timestamptz;
  v_ts       timestamptz := clock_timestamp();
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.status <> 'running' then
    raise exception 'الاسترجاع خلص أو اتقفل (%)', v_job.status using errcode = '22023';
  end if;
  if p_company_id is not null and p_company_id <> v_job.company_id then
    raise exception 'الاسترجاع ده لشركة تانية (%)', v_job.company_id
      using errcode = '22023';
  end if;

  v_done := v_job.tables_done;
  -- خريطة التأجيل محسوبة على كل جداول الاسترجاع وقت begin.
  v_defer := coalesce(v_job.defer, '{}'::jsonb);

  v_tables := array(
    select k
      from jsonb_object_keys(coalesce(p_tables, '{}'::jsonb)) k
     where k = any (v_job.tables_total)
       and not (k = any (v_done)));

  if v_slice and coalesce(array_length(v_tables, 1), 0) <> 1 then
    raise exception 'التقسيم بالصفوف لجدول واحد في النداء' using errcode = '22023';
  end if;

  if coalesce(array_length(v_tables, 1), 0) > 0 then
    -- أعمدة ممنوع تأجيلها (نفس حساب begin، للاحتياط في التأجيل الديناميكي).
    select coalesce(jsonb_object_agg(x.tbl, x.cols), '{}'::jsonb) into v_nodefer
      from (
        select c.conrelid::regclass::text as tbl,
               array_agg(distinct a.attname) as cols
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_job.tables_total)
           and exists (
             select 1 from pg_index i
              where i.indrelid = c.conrelid
                and i.indisunique
                and (
                  (i.indpred is not null
                   and pg_get_expr(i.indpred, i.indrelid)
                       ~* ('\m' || a.attname || '\M\s+IS\s+NULL'))
                  or (i.indexprs is not null
                      and pg_get_expr(i.indexprs, i.indrelid)
                          ~* ('\m' || a.attname || '\M'))
                )
           )
         group by 1
      ) x;

    v_order := public.backup_table_order(v_tables);
    v_left := v_order;

    while coalesce(array_length(v_left, 1), 0) > 0 loop
      v_guard := v_guard + 1;
      if v_guard > 60 then
        exit;
      end if;
      v_progress := false;
      v_pass := v_left;
      foreach v_t in array v_pass loop
        -- ميزانية وقت للنداء: الباقي يرجع pending لنداء تاني.
        exit when clock_timestamp() - v_ts > interval '3 seconds';
        select coalesce(array_agg(x), array[]::text[]) into v_deferred
          from jsonb_array_elements_text(coalesce(v_defer -> v_t, '[]'::jsonb)) x;

        select string_agg(format('%I', a.attname), ', ' order by a.attnum)
          into v_cols
          from pg_attribute a
         where a.attrelid = ('public.' || v_t)::regclass
           and a.attnum > 0
           and not a.attisdropped
           and a.attname in (
             select jsonb_object_keys(
               coalesce(p_tables -> v_t -> 0, '{}'::jsonb)))
           and not (a.attname = any (v_deferred));

        v_tbl_ts := clock_timestamp();
        begin
          -- جدول فاضي: بيتسجل خلص على طول، وإلا finish بيرفض يقفل.
          if v_cols is null then
            v_left := array_remove(v_left, v_t);
            v_done := v_done || v_t;
            v_progress := true;
            if p_debug then
              raise notice 'skip empty table %', v_t;
            end if;
            continue;
          end if;

          if v_slice then
            execute format(
              'insert into public.%I (%s) select %s from '
              'jsonb_populate_recordset(null::public.%I, $1) offset $2 limit $3',
              v_t, v_cols, v_cols, v_t)
              using coalesce(p_tables -> v_t, '[]'::jsonb),
                    coalesce(p_offset, 0), p_limit;
          else
            execute format(
              'insert into public.%I (%s) select %s from '
              'jsonb_populate_recordset(null::public.%I, $1)',
              v_t, v_cols, v_cols, v_t)
              using coalesce(p_tables -> v_t, '[]'::jsonb);
          end if;
          get diagnostics v_count = row_count;
          v_inserted := v_inserted || jsonb_build_object(v_t, v_count);
          if p_debug then
            raise notice 'insert %: % rows % ms (offset %)', v_t, v_count,
              round(extract(epoch from clock_timestamp() - v_tbl_ts) * 1000),
              coalesce(p_offset, 0);
          end if;

          -- قيم الأعمدة المؤجلة بتتحفظ في الـjob عشان finish يرجّعها.
          if coalesce(array_length(v_deferred, 1), 0) > 0 then
            foreach v_col in array v_deferred loop
              execute format(
                'select coalesce(jsonb_agg(jsonb_build_object(''id'', r.id, '
                '''v'', to_jsonb(r) -> %L)), ''[]''::jsonb) from '
                '(select * from jsonb_populate_recordset(null::public.%I, $1) '
                'offset $2 limit $3) r', v_col, v_t)
                into v_vals
                using coalesce(p_tables -> v_t, '[]'::jsonb),
                      coalesce(p_offset, 0), coalesce(p_limit, 2147483647);
              v_job.deferred := jsonb_set(
                coalesce(v_job.deferred, '{}'::jsonb),
                array[v_t],
                coalesce(v_job.deferred -> v_t, '{}'::jsonb)
                  || jsonb_build_object(v_col, coalesce(v_vals, '[]'::jsonb)),
                true);
            end loop;
          end if;

          v_expected := coalesce(nullif((v_job.row_counts ->> v_t)::int, 0),
                                 jsonb_array_length(
                                   coalesce(p_tables -> v_t, '[]'::jsonb)));
          v_sofar := coalesce((v_job.progress ->> v_t)::int, 0) + v_count;
          v_job.progress := jsonb_set(
            coalesce(v_job.progress, '{}'::jsonb),
            array[v_t], to_jsonb(v_sofar), true);

          -- الشريحة ما بتقفلش الجدول غير لما يوصل عدده، أو لما تخلص صفوفه.
          v_left := array_remove(v_left, v_t);
          if not v_slice or v_sofar >= v_expected or v_count = 0 then
            v_done := v_done || v_t;
          end if;
          v_progress := true;
        exception when integrity_constraint_violation then
          v_last_err := v_last_err || format('%s: %s; ', v_t, sqlerrm);
          if p_debug then
            raise notice 'insert % failed: %', v_t, sqlerrm;
          end if;
        end;
      end loop;

      exit when coalesce(array_length(v_left, 1), 0) = 0;
      exit when clock_timestamp() - v_ts > interval '3 seconds';

      if not v_progress then
        -- دورة: نأجّل عمود اختياري واحد ونعيد (وبيتسجل في الـjob).
        select c.conrelid::regclass::text as child, a.attname as col
          into v_edge
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_left)
           and c.confrelid::regclass::text = any (v_job.tables_total)
           and not (coalesce(v_defer -> c.conrelid::regclass::text,
                             '[]'::jsonb) ? a.attname)
           and not exists (
             select 1 from jsonb_array_elements_text(
                    coalesce(v_nodefer -> c.conrelid::regclass::text, '[]'::jsonb)) nd
              where nd = a.attname)
           and not exists (
             select 1 from pg_constraint cc
              where cc.conrelid = c.conrelid
                and cc.contype = 'c'
                and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
         order by (select count(*) from pg_constraint k
                    where k.conrelid = c.confrelid and k.contype = 'f') desc
         limit 1;

        if v_edge.child is null then
          exit;  -- مفيش حل جوّه النداء ده: الجداول دي تروح لنداء تاني
        end if;

        v_defer := jsonb_set(
          v_defer,
          array[v_edge.child],
          coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
        if p_debug then
          raise notice 'defer % . %', v_edge.child, v_edge.col;
        end if;
      end if;
    end loop;

    v_pending := v_left;
  end if;

  -- صف الشركة: بيانات الهوية بس. الشركة نفسها مش في جداول النسخ (tenant)،
  -- فالتطبيق بيبعته مع أول نداء وبنكتبه هنا.
  if p_tables ? 'companies' then
    v_profile := p_tables -> 'companies' -> 0;
    if v_profile is not null then
      update public.companies c set
        name                = coalesce(v_profile ->> 'name', c.name),
        legal_name          = v_profile ->> 'legal_name',
        tax_number          = v_profile ->> 'tax_number',
        commercial_register = v_profile ->> 'commercial_register',
        phone               = v_profile ->> 'phone',
        email               = v_profile ->> 'email',
        address             = v_profile ->> 'address',
        currency            = coalesce(v_profile ->> 'currency', c.currency),
        timezone            = coalesce(v_profile ->> 'timezone', c.timezone),
        logo_url            = v_profile ->> 'logo_url',
        updated_at          = now()
       where c.id = v_job.company_id;
    end if;
  end if;

  update public.backup_restore_jobs j
     set tables_done = (select coalesce(array_agg(distinct x), array[]::text[])
                          from unnest(j.tables_done || v_done) x),
         deferred    = coalesce(v_job.deferred, '{}'::jsonb),
         defer       = coalesce(v_defer, '{}'::jsonb),
         progress    = coalesce(v_job.progress, '{}'::jsonb),
         stats       = j.stats || v_inserted,
         updated_at  = now(),
         error       = nullif(v_last_err, '')
   where j.id = p_job_id;

  return jsonb_build_object(
    'job_id',   p_job_id,
    'inserted', v_inserted,
    'done',     to_jsonb(v_done),
    'pending',  to_jsonb(v_pending),
    'deferred', coalesce(v_job.deferred, '{}'::jsonb),
    'progress', coalesce(v_job.progress, '{}'::jsonb),
    'ms',       round(extract(epoch from clock_timestamp() - v_ts) * 1000));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_delete_chunk(p_job_id uuid, p_tables text[], p_company_id uuid DEFAULT NULL::uuid, p_debug boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job      record;
  v_rec      record;
  v_edge     record;
  v_tables   text[] := array[]::text[];
  v_left     text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_done     text[] := array[]::text[];
  v_t        text;
  v_n        bigint;
  v_progress boolean;
  v_broke    boolean;
  v_guard    int := 0;
  v_ts       timestamptz := clock_timestamp();
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.status <> 'running' then
    raise exception 'الاسترجاع خلص أو اتقفل (%)', v_job.status using errcode = '22023';
  end if;
  if p_company_id is not null and p_company_id <> v_job.company_id then
    raise exception 'الاسترجاع ده لشركة تانية (%)', v_job.company_id
      using errcode = '22023';
  end if;

  v_done := v_job.tables_deleted;
  v_tables := array(
    select x
      from unnest(coalesce(p_tables, array[]::text[])) x
     where x = any (v_job.tables_total)
       and not (x = any (v_done)));

  v_left := v_tables;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 30 then
      exit;
    end if;
    v_progress := false;
    v_pass := v_left;
    foreach v_t in array v_pass loop
      -- ميزانية وقت للنداء: الباقي يرجع pending لنداء تاني.
      exit when clock_timestamp() - v_ts > interval '3 seconds';
      begin
        if exists (select 1 from public.backup_company_tables() b
                    where b.table_name = v_t and b.role = 'indirect') then
          select * into v_rec from public.backup_company_tables() b
           where b.table_name = v_t;
          execute format(
            'delete from public.%I t where t.%I in '
            '(select p.id from public.%I p where p.company_id = $1)',
            v_t, v_rec.child_column, v_rec.parent_table)
            using v_job.company_id;
        else
          execute format('delete from public.%I where company_id = $1', v_t)
            using v_job.company_id;
        end if;
        v_left := array_remove(v_left, v_t);
        v_done := v_done || v_t;
        v_progress := true;
      exception when integrity_constraint_violation then
        null;  -- لسه فيه صف تابع: بيتأجل للدورة اللي بعدها
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;
    exit when clock_timestamp() - v_ts > interval '3 seconds';

    if not v_progress then
      -- دورة حقيقية: بنفكها بصف عمود اختياري بيشاور على جدول لسه فيه صفوف.
      v_broke := false;
      for v_edge in
        select c.conrelid::regclass::text as child, a.attname as col
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_left)
           and not exists (
             select 1 from pg_constraint cc
              where cc.conrelid = c.conrelid
                and cc.contype = 'c'
                and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
      loop
        begin
          execute format('update public.%I set %I = null where company_id = $1',
                         v_edge.child, v_edge.col)
            using v_job.company_id;
          v_broke := true;
        exception when others then
          null;
        end;
      end loop;

      if not v_broke then
        exit;  -- مفيش تقدم: الجداول دي تروح لنداء تاني
      end if;
    end if;
  end loop;

  update public.backup_restore_jobs j
     set tables_deleted = (select coalesce(array_agg(distinct x), array[]::text[])
                             from unnest(j.tables_deleted || v_done) x),
         updated_at = now()
   where j.id = p_job_id;

  if p_debug then
    raise notice 'delete chunk: done %, pending %, % ms',
      array_length(v_done, 1), array_length(v_left, 1),
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;

  return jsonb_build_object(
    'job_id',  p_job_id,
    'done',    to_jsonb(v_done),
    'pending', to_jsonb(v_left),
    'ms',      round(extract(epoch from clock_timestamp() - v_ts) * 1000));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_finish(p_job_id uuid, p_company_id uuid DEFAULT NULL::uuid, p_debug boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job      record;
  v_rec      record;
  v_col      text;
  v_col_type text;
  v_n        int;
  v_missing  text[];
  v_ts       timestamptz := clock_timestamp();
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.status <> 'running' then
    raise exception 'الاسترجاع خلص أو اتقفل (%)', v_job.status using errcode = '22023';
  end if;
  if p_company_id is not null and p_company_id <> v_job.company_id then
    raise exception 'الاسترجاع ده لشركة تانية (%)', v_job.company_id
      using errcode = '22023';
  end if;

  select coalesce(array_agg(x), array[]::text[]) into v_missing
    from unnest(v_job.tables_total) x
   where not (x = any (v_job.tables_deleted));
  if coalesce(array_length(v_missing, 1), 0) > 0 then
    raise exception 'فاضل جداول ما اتمسحتش: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  select coalesce(array_agg(x), array[]::text[]) into v_missing
    from unnest(v_job.tables_total) x
   where not (x = any (v_job.tables_done));
  if coalesce(array_length(v_missing, 1), 0) > 0 then
    raise exception 'فاضل جداول ما دخلتش: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  -- الأعمدة المؤجلة: القيم محفوظة في الـjob، مش محتاجين الملف تاني.
  for v_rec in
    select key as tbl, value as cols
      from jsonb_each(coalesce(v_job.deferred, '{}'::jsonb))
  loop
    for v_col in select key from jsonb_each(v_rec.cols) loop
      select format_type(a.atttypid, a.atttypmod) into v_col_type
        from pg_attribute a
       where a.attrelid = ('public.' || v_rec.tbl)::regclass
         and a.attname = v_col
         and a.attnum > 0 and not a.attisdropped;

      execute format(
        'update public.%I t set %I = (r ->> ''v'')::%s '
        'from jsonb_array_elements($1) r '
        'where t.id = (r ->> ''id'')::uuid',
        v_rec.tbl, v_col, coalesce(v_col_type, 'text'))
        using v_rec.cols -> v_col;
      get diagnostics v_n = row_count;
      if p_debug then
        raise notice 'deferred % . % : % rows', v_rec.tbl, v_col, v_n;
      end if;
    end loop;
  end loop;

  if p_debug then
    raise notice 'restore: deferred updates % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- أرصدة العملاء من المستندات، مش من العمود المنسوخ.
  if to_regclass('public.customers') is not null then
    update public.customers c
       set balance = public.customer_balance_expected(c.id)
     where c.company_id = v_job.company_id;
  end if;

  if p_debug then
    raise notice 'restore: customer balances % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;

  -- الأعداد لازم تساوي أعداد الملف. الفرق معناه استرجاع ناقص، والـjob
  -- بيتقفل failed عشان التطبيق يقول للمستخدم يعيد من الأول.
  declare
    v_rec2  record;
    v_rec3  record;
    v_actual bigint;
    v_mismatch jsonb := '{}'::jsonb;
  begin
    for v_rec2 in
      select key as tbl, value as cnt
        from jsonb_each(coalesce(v_job.row_counts, '{}'::jsonb))
    loop
      continue when to_regclass('public.' || v_rec2.tbl) is null;
      select * into v_rec3 from public.backup_company_tables() b
       where b.table_name = v_rec2.tbl;
      continue when not found;

      if v_rec3.role = 'tenant' then
        execute format('select count(*) from public.%I where id = $1', v_rec2.tbl)
          into v_actual using v_job.company_id;
      elsif v_rec3.role = 'indirect' then
        execute format(
          'select count(*) from public.%I t where t.%I in '
          '(select p.id from public.%I p where p.company_id = $1)',
          v_rec2.tbl, v_rec3.child_column, v_rec3.parent_table)
          into v_actual using v_job.company_id;
      else
        execute format('select count(*) from public.%I where company_id = $1', v_rec2.tbl)
          into v_actual using v_job.company_id;
      end if;

      if v_actual <> (v_rec2.cnt)::bigint then
        v_mismatch := v_mismatch || jsonb_build_object(v_rec2.tbl,
          jsonb_build_object('file', (v_rec2.cnt)::bigint, 'db', v_actual));
      end if;
    end loop;

    -- التريجرات ترجع آخر حاجة، بعد كل الكتابة.
    perform public.backup_restore_triggers_on();

    update public.backup_restore_jobs j
       set status = case when v_mismatch = '{}'::jsonb then 'done' else 'failed' end,
           updated_at = now(),
           error = case when v_mismatch = '{}'::jsonb then null
                        else 'أعداد مش مطابقة: ' || v_mismatch::text end
     where j.id = p_job_id;

    return jsonb_build_object(
      'job_id',     p_job_id,
      'status',     case when v_mismatch = '{}'::jsonb then 'done' else 'failed' end,
      'company_id', v_job.company_id,
      'counts_ok',  v_mismatch = '{}'::jsonb,
      'mismatches', v_mismatch,
      'inserted',   v_job.stats,
      'deferred',   v_job.deferred);
  end;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_preview(p_company_id uuid, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_rec       record;
  v_in_file   int;
  v_in_db     int;
  v_tables    jsonb := '[]'::jsonb;
  v_missing   text[] := array[]::text[];
  v_extra     text[] := array[]::text[];
  v_warn      jsonb := '[]'::jsonb;
  v_file_co   text;
  v_file_tabs jsonb;
  v_counts    jsonb;
  v_rows_file bigint := 0;
  v_rows_db   bigint := 0;
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  perform set_config('statement_timeout', '300s', true);

  if p_payload is null or p_payload -> 'manifest' is null then
    raise exception 'الملف مفيهوش بيانات النسخة' using errcode = '22023';
  end if;

  v_file_co := p_payload -> 'manifest' ->> 'company_id';
  if v_file_co is null then
    raise exception 'الملف مفيهوش بيانات الشركة' using errcode = '22023';
  end if;
  if v_file_co <> p_company_id::text then
    raise exception 'النسخة دي لشركة تانية: %', v_file_co using errcode = '22023';
  end if;

  -- قايمة جداول الملف = اتحاد (مفاتيح tables) و(مفاتيح row_counts) و
  -- (عناصر manifest.tables). التطبيق بيبعت للـpreview الـmanifest بس
  -- (عشان الملف كامل يترفع مرة واحدة وقت الاسترجاع)، فالاعتماد على
  -- p_payload->'tables' لوحده كان بيطلع كل الجداول ناقصة.
  v_file_tabs := coalesce((
    select jsonb_agg(k order by k)
      from (
        select jsonb_object_keys(coalesce(p_payload -> 'tables', '{}'::jsonb)) as k
        union
        select jsonb_object_keys(coalesce(p_payload -> 'manifest' -> 'row_counts',
                                          '{}'::jsonb))
        union
        select jsonb_array_elements_text(
                 coalesce(p_payload -> 'manifest' -> 'tables', '[]'::jsonb))
      ) u
     where k is not null
  ), '[]'::jsonb);
  v_counts    := coalesce(p_payload -> 'manifest' -> 'row_counts', '{}'::jsonb);

  for v_rec in select * from public.backup_company_tables() order by table_name
  loop
    continue when v_rec.role in ('derived', 'excluded');

    v_in_file := case
      when jsonb_typeof(p_payload -> 'tables' -> v_rec.table_name) = 'array'
        then jsonb_array_length(p_payload -> 'tables' -> v_rec.table_name)
      else coalesce((v_counts ->> v_rec.table_name)::int, 0)
    end;

    if v_rec.role = 'tenant' then
      v_in_db := case when exists (
        select 1 from public.companies c where c.id = p_company_id) then 1 else 0 end;
    elsif v_rec.role = 'indirect' then
      execute format(
        'select count(*) from public.%I t where t.%I in '
        '(select p.id from public.%I p where p.company_id = $1)',
        v_rec.table_name, v_rec.child_column, v_rec.parent_table)
        into v_in_db using p_company_id;
    else
      execute format('select count(*) from public.%I where company_id = $1',
                     v_rec.table_name)
        into v_in_db using p_company_id;
    end if;

    if not (v_file_tabs ? v_rec.table_name) then
      v_missing := v_missing || v_rec.table_name;
    end if;

    v_rows_file := v_rows_file + v_in_file;
    v_rows_db   := v_rows_db   + v_in_db;

    v_tables := v_tables || jsonb_build_object(
      'table',   v_rec.table_name,
      'role',    v_rec.role,
      'in_file', v_in_file,
      'in_db',   v_in_db);
  end loop;

  -- جداول في الملف ومش في القاعدة دي (جدول اتشال أو اتغيّر اسمه).
  select coalesce(array_agg(k order by k), array[]::text[]) into v_extra
    from jsonb_array_elements_text(v_file_tabs) as k
   where not exists (
     select 1 from public.backup_company_tables() t where t.table_name = k);

  if array_length(v_missing, 1) > 0 then
    v_warn := v_warn || to_jsonb((
      'النسخة ناقصة جداول: ' || array_to_string(v_missing, '، ') ||
      '. الاسترجاع مش هيكمل.')::text);
  end if;
  if array_length(v_extra, 1) > 0 then
    v_warn := v_warn || to_jsonb((
      'في الملف جداول مش موجودة في القاعدة دي: ' ||
      array_to_string(v_extra, '، ') || '.')::text);
  end if;
  if coalesce((p_payload -> 'manifest' ->> 'format_version')::int, 1) < 2 then
    v_warn := v_warn || to_jsonb((
      'النسخة دي قديمة: اتعملت قبل تغطية كل الجداول، وناقصها بيانات. ' ||
      'لازم تتاخد نسخة جديدة بعد التحديث.')::text);
  end if;

  v_warn := v_warn || to_jsonb(
    'أرصدة المخزون بترجع زي ما هي من الملف، وأرصدة العملاء بتتحسب من المستندات.'::text);
  v_warn := v_warn || to_jsonb(
    'الاشتراك والخطة وحالة التجميد مش هتترجع؛ بيانات هوية الشركة بس.'::text);

  return jsonb_build_object(
    'company_id',     p_company_id,
    'file_company',   v_file_co,
    'exported_at',    p_payload -> 'manifest' ->> 'exported_at',
    'format_version', coalesce((p_payload -> 'manifest' ->> 'format_version')::int, 1),
    'tables',         v_tables,
    'missing_tables', to_jsonb(v_missing),
    'extra_tables',   to_jsonb(v_extra),
    'rows_in_file',   v_rows_file,
    'rows_in_db',     v_rows_db,
    'rebuilds',       jsonb_build_array('customers.balance'),
    'warnings',       v_warn,
    'blocked',        array_length(v_missing, 1) > 0);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_start(p_job_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job     record;
  v_missing jsonb := '{}'::jsonb;
  v_rec     record;
  v_n       int;
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.phase <> 'uploading' then
    raise exception 'الاسترجاع مش في مرحلة الرفع (%)', v_job.phase
      using errcode = '22023';
  end if;

  for v_rec in
    select key as tbl, value as cnt
      from jsonb_each(coalesce(v_job.row_counts, '{}'::jsonb))
  loop
    select count(*) into v_n
      from public.backup_stage_rows s
     where s.job_id = p_job_id and s.table_name = v_rec.tbl;
    if v_n <> (v_rec.cnt)::int then
      v_missing := v_missing || jsonb_build_object(v_rec.tbl,
        jsonb_build_object('staged', v_n, 'expected', (v_rec.cnt)::int));
    end if;
  end loop;

  if v_missing <> '{}'::jsonb then
    raise exception 'فيه جداول ما اترفعتش كاملة: %', v_missing::text
      using errcode = '22023';
  end if;

  update public.backup_restore_jobs j
     set phase = 'ready', updated_at = now()
   where j.id = p_job_id;

  return jsonb_build_object('job_id', p_job_id, 'phase', 'ready');
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_restore_status(p_job_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job     record;
  v_staged  jsonb;
  v_missing jsonb;
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;

  select coalesce(jsonb_object_agg(s.table_name, s.n), '{}'::jsonb) into v_staged
    from (select table_name, count(*) as n
            from public.backup_stage_rows
           where job_id = p_job_id
           group by 1) s;

  select coalesce(jsonb_object_agg(k, jsonb_build_object(
           'staged', coalesce((v_staged ->> k)::int, 0),
           'expected', coalesce((v_job.row_counts ->> k)::int, 0))), '{}'::jsonb)
    into v_missing
    from jsonb_object_keys(coalesce(v_job.row_counts, '{}'::jsonb)) k;

  return jsonb_build_object(
    'job_id',     p_job_id,
    'company_id', v_job.company_id,
    'phase',      v_job.phase,
    'status',     v_job.status,
    'error',      v_job.error,
    'tables',     v_missing,
    'applied',    v_job.applied_rows,
    'started_at', v_job.started_at,
    'applied_at', v_job.applied_at);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_stage_begin(p_company_id uuid, p_manifest jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_missing  text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_t        text;
  v_job      uuid;
  v_order    text[];
  v_cyclic   text[] := array[]::text[];
  v_nodefer  jsonb := '{}'::jsonb;
  v_defer    jsonb := '{}'::jsonb;
  v_edge     record;
  v_uid      uuid := auth.uid();
  v_busy     uuid;
begin
  if not public.has_company_role(p_company_id, array['owner'])
     and not exists (
       select 1 from public.backup_restore_jobs j
        where j.company_id = p_company_id
          and j.owner_id = auth.uid()
          and j.owner_id is not null) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  if coalesce(p_manifest ->> 'company_id', '') <> p_company_id::text then
    raise exception 'النسخة دي مش للشركة دي (%)',
      coalesce(p_manifest ->> 'company_id', 'فاضي') using errcode = '22023';
  end if;

  select coalesce(array_agg(t.table_name order by t.table_name), array[]::text[])
    into v_missing
    from public.backup_company_tables() t
   where t.role not in ('derived', 'excluded')
     and not (coalesce(p_manifest -> 'tables', '[]'::jsonb) ? t.table_name);

  if array_length(v_missing, 1) > 0 then
    raise exception 'النسخة ناقصة جداول: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  -- استرجاع شغال بالفعل: ما بنبدأش واحد تاني.
  select j.id into v_busy
    from public.backup_restore_jobs j
   where j.company_id = p_company_id
     and j.status = 'running'
     and j.phase in ('uploading', 'ready', 'applying')
   limit 1;
  if v_busy is not null then
    raise exception 'فيه استرجاع شغال بالفعل على الشركة دي (%)', v_busy
      using errcode = '22023';
  end if;

  select coalesce(array_agg(distinct t.table_name), array[]::text[])
    into v_tables
    from public.backup_company_tables() t
   where t.role in ('source', 'indirect');

  -- أعمدة ممنوع تأجيلها (زي 4ب): تصفيرها بيكسر unique index بدل ما يصلّحه.
  select coalesce(jsonb_object_agg(x.tbl, x.cols), '{}'::jsonb) into v_nodefer
    from (
      select c.conrelid::regclass::text as tbl,
             array_agg(distinct a.attname) as cols
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_tables)
         and exists (
           select 1 from pg_index i
            where i.indrelid = c.conrelid
              and i.indisunique
              and (
                (i.indpred is not null
                 and pg_get_expr(i.indpred, i.indrelid)
                     ~* ('\m' || a.attname || '\M\s+IS\s+NULL'))
                or (i.indexprs is not null
                    and pg_get_expr(i.indexprs, i.indrelid)
                        ~* ('\m' || a.attname || '\M'))
              )
         )
       group by 1
    ) x;

  -- التأجيل على كل جداول الاسترجاع مرة واحدة (بيتقري في apply).
  v_cyclic := public.backup_cyclic_tables(v_tables);
  if coalesce(array_length(v_cyclic, 1), 0) > 0 then
    for v_edge in
      select c.conrelid::regclass::text as child, a.attname as col
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_cyclic)
         and c.confrelid::regclass::text = any (v_cyclic)
         and not exists (
           select 1 from jsonb_array_elements_text(
                  coalesce(v_nodefer -> c.conrelid::regclass::text, '[]'::jsonb)) nd
            where nd = a.attname)
         and not exists (
           select 1 from pg_constraint cc
            where cc.conrelid = c.conrelid
              and cc.contype = 'c'
              and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
    loop
      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
    end loop;
  end if;

  v_order := public.backup_table_order(v_tables);

  insert into public.backup_restore_jobs (company_id, owner_id, created_by,
                                          tables_total, row_counts, defer,
                                          phase, status, stats)
  values (p_company_id, v_uid, v_uid, v_tables,
          coalesce(p_manifest -> 'row_counts', '{}'::jsonb), v_defer,
          'uploading', 'running', jsonb_build_object('began_at', now()))
  returning id into v_job;

  return jsonb_build_object(
    'job_id',     v_job,
    'company_id', p_company_id,
    'tables',     to_jsonb(v_order),
    'row_counts', coalesce(p_manifest -> 'row_counts', '{}'::jsonb),
    'deferred',   v_defer);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_backup_stage_upload(p_job_id uuid, p_table text, p_rows jsonb, p_offset integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job    record;
  v_off    int;
  v_count  int;
  v_total  int;
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.phase <> 'uploading' then
    raise exception 'الرفع اتقفل (%)', v_job.phase using errcode = '22023';
  end if;
  -- companies مش في tables_total (صف الشركة = tenant)، بس لازم يترفع كمان
  -- لأن هوية الشركة بتتكتب منه في apply.
  if not (p_table = any (v_job.tables_total)) and p_table <> 'companies' then
    raise exception 'جدول مش في النسخة: %', p_table using errcode = '22023';
  end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'الجزء لازم يكون مصفوفة صفوف' using errcode = '22023';
  end if;

  v_off := coalesce(p_offset, 0);

  insert into public.backup_stage_rows (job_id, table_name, row_no, data)
  select p_job_id, p_table, v_off + (e.ord - 1), e.value
    from jsonb_array_elements(p_rows) with ordinality as e(value, ord)
  on conflict (job_id, table_name, row_no) do nothing;

  get diagnostics v_count = row_count;

  select count(*) into v_total
    from public.backup_stage_rows s
   where s.job_id = p_job_id and s.table_name = p_table;

  update public.backup_restore_jobs j
     set updated_at = now()
   where j.id = p_job_id;

  return jsonb_build_object(
    'table', p_table,
    'inserted', v_count,
    'staged', v_total,
    'expected', coalesce((v_job.row_counts ->> p_table)::int, 0));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_limit_status(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company public.companies;
  v_usage   jsonb;
  v_exceeded text[] := '{}';
  v_assigned jsonb;
begin
  select * into v_company from public.companies where id = p_company_id;
  if v_company.id is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  v_usage := public.company_usage(p_company_id);

  -- آخر إسناد باقة مسجّل (للاسم والمعرّف فقط، لا للحدود)
  select jsonb_build_object(
           'plan_row_id', a.metadata->>'plan_row_id',
           'plan_name', a.metadata->>'plan_name',
           'plan_label', a.metadata->>'plan_label',
           'assigned_at', a.created_at)
    into v_assigned
    from public.audit_logs a
   where a.entity_type = 'company'
     and a.entity_id = p_company_id
     and a.action = 'company.plan_assigned'
   order by a.created_at desc
   limit 1;

  if v_company.max_users is not null and (v_usage->>'users')::int > v_company.max_users then
    v_exceeded := array_append(v_exceeded, 'users');
  end if;
  if v_company.max_products is not null and (v_usage->>'products')::int > v_company.max_products then
    v_exceeded := array_append(v_exceeded, 'products');
  end if;
  if v_company.max_invoices_month is not null and (v_usage->>'invoices_month')::int > v_company.max_invoices_month then
    v_exceeded := array_append(v_exceeded, 'invoices_month');
  end if;
  if v_company.max_branches is not null and (v_usage->>'branches')::int > v_company.max_branches then
    v_exceeded := array_append(v_exceeded, 'branches');
  end if;
  if v_company.max_reps is not null and (v_usage->>'reps')::int > v_company.max_reps then
    v_exceeded := array_append(v_exceeded, 'reps');
  end if;

  return jsonb_build_object(
    'company_id', p_company_id,
    'company_name', v_company.name,
    'plan_id', v_company.plan_id,
    'plan_tier', v_company.plan_id,
    'assigned_plan', v_assigned,
    'usage', v_usage,
    'limits', jsonb_build_object(
      'users', v_company.max_users,
      'products', v_company.max_products,
      'invoices_month', v_company.max_invoices_month,
      'branches', v_company.max_branches,
      'reps', v_company.max_reps
    ),
    'exceeded', to_jsonb(v_exceeded),
    'over_limit', cardinality(v_exceeded) > 0
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_limits_snapshot(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_plan text;
begin
  if auth.uid() is null then
    raise exception 'PERMISSION_DENIED: محتاج مستخدم مسجّل' using errcode = '42501';
  end if;
  if not (public.is_company_member(p_company_id) or public.is_platform_admin()) then
    raise exception 'PERMISSION_DENIED: المستخدم مش عضو في الشركة' using errcode = '42501';
  end if;
  select split_part(sp.label, ' — ', 1)
    into v_plan
    from public.companies c
    left join public.subscription_plans sp
      on (sp.id::text = c.plan_id or sp.name = c.plan_id)
   where c.id = p_company_id
   limit 1;
  return jsonb_build_object(
    'plan', v_plan,
    'items', jsonb_build_object(
      'users',    jsonb_build_object('limit', public.company_plan_limit(p_company_id,'users'),    'usage', public.company_usage(p_company_id,'users')),
      'branches', jsonb_build_object('limit', public.company_plan_limit(p_company_id,'branches'), 'usage', public.company_usage(p_company_id,'branches')),
      'reps',     jsonb_build_object('limit', public.company_plan_limit(p_company_id,'reps'),     'usage', public.company_usage(p_company_id,'reps')),
      'products', jsonb_build_object('limit', public.company_plan_limit(p_company_id,'products'), 'usage', public.company_usage(p_company_id,'products')),
      'devices',  jsonb_build_object('limit', public.company_plan_limit(p_company_id,'devices'),  'usage', public.company_usage(p_company_id,'devices'))
    )
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_plan_limit(p_company_id uuid, p_kind text)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           -- الديمو مفتوح لأي حد من أي متصفح، والحساب واحد بيتشارك فيه
           -- الكل. سقف ثابت معناه إن أول عدد قليل من الزوار بيقفلوه.
           when exists (
                  select 1
                    from public.company_members m
                    join auth.users u on u.id = m.user_id
                   where m.company_id = p_company_id
                     and u.email = 'demo@hesaby.app'
                )
           then null
           -- نفس جسم الإنتاج: عمود الشركة لو موجود، وإلا عمود الخطة.
           else coalesce(
                  case p_kind
                    when 'users'    then c.max_users
                    when 'branches' then c.max_branches
                    when 'reps'     then c.max_reps
                    when 'products' then c.max_products
                    when 'devices'  then c.max_devices
                  end,
                  case p_kind
                    when 'users'    then sp.max_users
                    when 'branches' then sp.max_branches
                    when 'reps'     then sp.max_reps
                    when 'products' then sp.max_products
                    when 'devices'  then sp.max_devices
                  end
                )
         end
    from public.companies c
    left join lateral (
      select s.*
        from public.subscription_plans s
       where s.id::text = c.plan_id
          or s.name    = c.plan_id
          or s.tier    = c.plan_id
       order by (s.id::text = c.plan_id or s.name = c.plan_id) desc,
                s.is_active desc,
                s.sort_order asc
       limit 1
    ) sp on true
   where c.id = p_company_id;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_usage(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_month_start timestamptz := date_trunc('month', now() at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
begin
  return jsonb_build_object(
    'users',          (select count(*) from public.company_members m where m.company_id = p_company_id and m.is_active),
    'products',       (select count(*) from public.products p where p.company_id = p_company_id),
    'invoices_month', (select count(*) from public.sales s where s.company_id = p_company_id and s.created_at >= v_month_start),
    'branches',       (select count(*) from public.branches b where b.company_id = p_company_id),
    'reps',           (select count(*) from public.sales_reps sr where sr.company_id = p_company_id and sr.is_active)
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.company_usage(p_company_id uuid, p_kind text)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_kind
           when 'users' then
             (select count(*)::int from public.company_members
               where company_id = p_company_id and is_active)
           when 'branches' then
             (select count(*)::int from public.branches
               where company_id = p_company_id and is_active)
           when 'reps' then
             (select count(*)::int from public.sales_reps
               where company_id = p_company_id and is_active)
           when 'products' then
             (select count(*)::int from public.products
               where company_id = p_company_id and is_active)
           when 'devices' then
             (select count(*)::int from public.company_devices
               where company_id = p_company_id and removed_at is null)
         end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.compute_purchase_item_line_total()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.line_total := new.quantity * new.unit_cost;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.compute_sale_balance_snapshot(p_sale_id uuid)
 RETURNS TABLE(previous_balance numeric, total_required numeric, paid_at_sale numeric, new_balance numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with s as (
    select * from public.sales where id = p_sale_id
  ),
  tz as (
    select coalesce(c.timezone, 'Africa/Cairo') as name
      from public.companies c, s
     where c.id = s.company_id
  ),
  prev as (
    select
      coalesce((
        select sum(x.total - x.paid_amount)
          from public.sales x
         where x.customer_id = s.customer_id
           and x.status = 'confirmed'
           and x.sale_date < s.sale_date
      ), 0)
      + coalesce((
        select -sum(p.amount)
          from public.customer_payments p
         where p.customer_id = s.customer_id
           and p.created_at < s.sale_date
      ), 0)
      + coalesce((
        select -sum(r.total)
          from public.sale_returns r
         where r.customer_id = s.customer_id
           and r.status = 'confirmed'
           and r.refund_method = 'credit_note'
           -- return_date is a `date`. Casting it to timestamptz uses the
           -- session timezone (UTC on Supabase), which puts a same-day return
           -- before an invoice made after local midnight. Anchor it to the
           -- company's timezone instead — the rule in
           -- docs/date-column-type-inconsistency.md.
           and (r.return_date::timestamp at time zone
                (select name from tz)) < s.sale_date
      ), 0)
      -- The adjustment moves the live balance by +amount
      -- (apply_customer_balance_adjustment), so it moves the snapshot the
      -- same way. Leaving it out is what put two different balances on the
      -- same invoice.
      + coalesce((
        select sum(a.amount)
          from public.customer_balance_adjustments a
         where a.customer_id = s.customer_id
           and a.company_id = s.company_id
           and a.created_at < s.sale_date
      ), 0) as v_prev
      from s
  ),
  paid as (
    select coalesce((
             select sum(sp.amount)
               from public.sale_payments sp
              where sp.sale_id = s.id
           ), 0) as v_paid
      from s
  )
  select
    prev.v_prev,
    prev.v_prev + s.total,
    case when paid.v_paid = 0 then coalesce(s.paid_amount, 0) else paid.v_paid end,
    prev.v_prev + s.total
      - case when paid.v_paid = 0 then coalesce(s.paid_amount, 0) else paid.v_paid end
    from s, prev, paid;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.compute_sale_item_line_total()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.line_total := new.quantity * new.unit_price;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.confirm_stock_count_session(p_session_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_company_id  uuid;
  v_branch_id   uuid;
  v_status      text;
  v_item        record;
  v_variance    numeric;
  v_movement    text;
  v_count       integer := 0;
  v_created_by  uuid := auth.uid();
begin
  -- ✅ الإصلاح: إضافة FOR UPDATE لقفل الصف ومنع التزامن
  select company_id, branch_id, status
    into v_company_id, v_branch_id, v_status
  from public.stock_count_sessions
  where id = p_session_id
  for update;

  if v_company_id is null then
    raise exception 'Not found: stock_count_session %', p_session_id
      using errcode = 'P0002';
  end if;

  if public.is_company_member(v_company_id) is distinct from true then
    raise exception 'Permission denied: not a member'
      using errcode = '42501';
  end if;

  if public.has_permission(v_company_id, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'Validation failed: session is %, not draft', v_status
      using errcode = '22023';
  end if;

  for v_item in
    select
      sci.id,
      sci.product_id,
      sci.unit_id,
      sci.expected_quantity,
      sci.actual_quantity
    from public.stock_count_items sci
    where sci.session_id = p_session_id
      and sci.actual_quantity is not null
  loop
    v_variance := v_item.actual_quantity - v_item.expected_quantity;
    if v_variance = 0 then
      continue;
    end if;

    v_movement := case
      when v_variance > 0 then 'adjustment_in'
      else 'adjustment_out'
    end;

    insert into public.stock_movements (
      company_id, branch_id, product_id,
      movement_type, quantity, unit_id,
      reference_type, reference_id,
      notes, created_by
    ) values (
      v_company_id,
      v_branch_id,
      v_item.product_id,
      v_movement,
      v_variance,
      v_item.unit_id,
      'stock_count',
      p_session_id,
      'تسوية جرد',
      v_created_by
    );

    v_count := v_count + 1;
  end loop;

  update public.stock_count_sessions
  set status = 'confirmed',
      confirmed_at = now(),
      updated_at = now()
  where id = p_session_id;

  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_admin_notification(p_title text, p_message text, p_type text, p_action_url text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('notifications.send');

  insert into public.admin_notifications (title, message, type, action_url)
  values (p_title, p_message, p_type, p_action_url);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_default_company_settings()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  insert into public.company_settings (company_id)
  values (new.id)
  on conflict (company_id) do nothing;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_employee_user(p_employee_id uuid, p_login_code text, p_password text, p_role text DEFAULT 'cashier'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_company_id uuid;
  v_full_name  text;
  v_email      text;
  v_user_id    uuid;
  v_member_id  uuid;
  v_code       text;
begin
  -- Validate role
  if p_role not in ('admin', 'manager', 'cashier', 'inventory_clerk') then
    raise exception 'دور غير صالح: %', p_role using errcode = '22023';
  end if;

  -- Normalize code
  v_code := lower(trim(p_login_code));

  -- Find the employee
  select company_id, full_name
    into v_company_id, v_full_name
    from public.employees
   where id = p_employee_id;

  if v_company_id is null then
    raise exception 'الموظف غير موجود' using errcode = '22023';
  end if;

  -- Authorize: caller must be owner or admin of that company
  if not public.has_company_role(
    v_company_id, array['owner', 'admin']
  ) then
    raise exception 'ليس لديك صلاحية لإنشاء حساب لهذا الموظف'
      using errcode = '42501';
  end if;

  -- Reject if the employee already has an account
  if exists (
    select 1 from public.employees
     where id = p_employee_id
       and company_member_id is not null
  ) then
    raise exception 'هذا الموظف لديه حساب بالفعل' using errcode = '23505';
  end if;

  -- Validate code format
  if v_code !~ '^[a-z0-9_-]{3,30}$' then
    raise exception 'الكود يجب أن يكون 3-30 حرف (a-z، 0-9، _، -)'
      using errcode = '22023';
  end if;

  -- Validate password
  if char_length(p_password) < 6 then
    raise exception 'كلمة السر قصيرة جدًا (6 أحرف على الأقل)'
      using errcode = '22023';
  end if;

  v_email := v_code || '@hesaby.local';

  -- Reject if the code is already taken system-wide
  if exists (select 1 from auth.users where lower(email) = v_email) then
    raise exception 'الكود "%" مستخدم بالفعل. اختر كودًا آخر.', p_login_code
      using errcode = '23505';
  end if;

  -- ---- Create auth.users ----
  v_user_id := gen_random_uuid();

  insert into auth.users (
    id,
    instance_id,
    aud,
    role,
    email,
    encrypted_password,
    email_confirmed_at,
    raw_app_meta_data,
    raw_user_meta_data,
    created_at,
    updated_at,
    confirmation_token,
    email_change,
    email_change_token_new,
    recovery_token
  ) values (
    v_user_id,
    '00000000-0000-0000-0000-000000000000',
    'authenticated',
    'authenticated',
    v_email,
    crypt(p_password, gen_salt('bf')),
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('full_name', v_full_name, 'login_code', v_code),
    now(),
    now(),
    '',
    '',
    '',
    ''
  );

  -- ---- Create auth.identities ----
  insert into auth.identities (
    id,
    user_id,
    provider_id,
    identity_data,
    provider,
    last_sign_in_at,
    created_at,
    updated_at
  ) values (
    gen_random_uuid(),
    v_user_id,
    v_user_id::text,
    jsonb_build_object(
      'sub', v_user_id::text,
      'email', v_email,
      'email_verified', true
    ),
    'email',
    now(),
    now(),
    now()
  );

  -- ---- Add company_member ----
  insert into public.company_members (
    company_id, user_id, role, is_active
  ) values (
    v_company_id, v_user_id, p_role, true
  )
  returning id into v_member_id;

  -- ---- Link employee ----
  update public.employees
     set company_member_id = v_member_id,
         login_code        = v_code
   where id = p_employee_id;

  return jsonb_build_object(
    'success', true,
    'user_id', v_user_id,
    'member_id', v_member_id,
    'login_code', v_code
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_invoice_atomic(p_invoice jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_invoice_id UUID;
    v_idempotency TEXT;
    v_existing UUID;
    v_type TEXT;
    v_status TEXT;
    v_customer_id UUID;
    v_supplier_id UUID;
    v_item JSONB;
    v_items JSONB;
    v_sign INTEGER;
    v_old_bal NUMERIC;
    v_new_bal NUMERIC;
    v_remaining NUMERIC;
    v_used_bal NUMERIC;
    v_paid NUMERIC;
    v_change NUMERIC;
    v_cash NUMERIC;
    v_transfer NUMERIC;
    v_card NUMERIC;
    v_computed_subtotal NUMERIC := 0;
    v_subtotal NUMERIC;
    v_discount NUMERIC;
    v_total NUMERIC;
    v_invoice_number TEXT;
    v_qty NUMERIC;
    v_price NUMERIC;
    v_methods_total NUMERIC;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    v_invoice_id  := COALESCE((p_invoice->>'id')::uuid, gen_random_uuid());
    v_idempotency := NULLIF(p_invoice->>'idempotency_key', '');
    v_type        := COALESCE(p_invoice->>'type', 'sale');
    v_status      := COALESCE(p_invoice->>'status', 'paid');
    v_customer_id := NULLIF(p_invoice->>'customer_id', '')::uuid;
    v_supplier_id := NULLIF(p_invoice->>'supplier_id', '')::uuid;
    v_items       := COALESCE(p_invoice->'items', '[]'::jsonb);

    IF jsonb_typeof(v_items) <> 'array' THEN
        RAISE EXCEPTION 'items must be array' USING errcode='P0004';
    END IF;

    IF v_idempotency IS NOT NULL THEN
        SELECT id INTO v_existing FROM invoices
         WHERE tenant_id = v_tenant AND idempotency_key = v_idempotency LIMIT 1;
        IF FOUND THEN
            RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
        END IF;
    END IF;

    SELECT id INTO v_existing FROM invoices WHERE id = v_invoice_id;
    IF FOUND THEN
        RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
    END IF;

    FOR v_item IN SELECT * FROM jsonb_array_elements(v_items)
    LOOP
        IF COALESCE(v_item->>'productId', v_item->>'product_id') IS NULL THEN
            RAISE EXCEPTION 'item missing productId' USING errcode='P0005';
        END IF;
        v_qty   := COALESCE((v_item->>'quantity')::numeric, 0);
        v_price := COALESCE((v_item->>'price')::numeric, 0);
        IF v_qty <= 0 THEN
            RAISE EXCEPTION 'quantity must be > 0' USING errcode='P0005';
        END IF;
        IF v_price < 0 THEN
            RAISE EXCEPTION 'price must be >= 0' USING errcode='P0005';
        END IF;
        v_computed_subtotal := v_computed_subtotal + (v_qty * v_price);
    END LOOP;
    v_computed_subtotal := ROUND(v_computed_subtotal, 2);

    v_subtotal := COALESCE((p_invoice->>'subtotal')::numeric, 0);
    v_discount := COALESCE((p_invoice->>'discount')::numeric, 0);
    v_total    := COALESCE((p_invoice->>'total')::numeric, 0);

    IF ABS(v_subtotal - v_computed_subtotal) > 0.01 THEN
        RAISE EXCEPTION 'subtotal mismatch: computed %, provided %',
            v_computed_subtotal, v_subtotal USING errcode='P0006';
    END IF;
    IF v_discount < 0 OR v_discount > v_computed_subtotal THEN
        RAISE EXCEPTION 'invalid discount' USING errcode='P0006';
    END IF;
    IF ABS(v_total - (v_computed_subtotal - v_discount)) > 0.01 THEN
        RAISE EXCEPTION 'total mismatch: expected %, provided %',
            (v_computed_subtotal - v_discount), v_total USING errcode='P0006';
    END IF;

    v_cash     := COALESCE((p_invoice->>'cash_paid')::numeric, 0);
    v_transfer := COALESCE((p_invoice->>'transfer_paid')::numeric, 0);
    v_card     := COALESCE((p_invoice->>'card_paid')::numeric, 0);
    v_used_bal := COALESCE((p_invoice->>'used_balance')::numeric, 0);
    v_paid     := COALESCE((p_invoice->>'paid')::numeric, 0);
    v_remaining := COALESCE((p_invoice->>'remaining')::numeric, 0);
    v_change   := COALESCE((p_invoice->>'change_amount')::numeric, 0);

    IF v_remaining > 0 AND v_customer_id IS NULL THEN
        RAISE EXCEPTION 'remaining > 0 requires customer_id' USING errcode='P0006';
    END IF;

    IF v_status NOT IN ('held','voided') THEN
        IF ABS((v_paid + v_remaining) - v_total) > 0.01 THEN
            RAISE EXCEPTION 'paid+remaining mismatch: paid=%, remaining=%, total=%',
                v_paid, v_remaining, v_total USING errcode='P0006';
        END IF;

        v_methods_total := v_cash + v_transfer + v_card + v_used_bal;
        IF ABS(v_methods_total - (v_paid + v_change)) > 0.01 THEN
            RAISE EXCEPTION 'payment methods mismatch: methods=%, paid=%, change=%',
                v_methods_total, v_paid, v_change USING errcode='P0006';
        END IF;
    END IF;

    v_invoice_number := NULLIF(trim(COALESCE(p_invoice->>'invoice_number', '')), '');
    IF v_invoice_number IS NULL THEN
        v_invoice_number := next_invoice_number(p_invoice->>'device_id');
    END IF;

    INSERT INTO invoices (
        id, tenant_id, invoice_number, type, date,
        customer_id, customer_name, supplier_id, supplier_name,
        items, subtotal, discount, total,
        cash_paid, transfer_paid, card_paid, used_balance,
        paid, remaining, change_amount, payment_method, status,
        notes, created_by, device_id, idempotency_key, synced_at
    ) VALUES (
        v_invoice_id, v_tenant, v_invoice_number, v_type,
        COALESCE((p_invoice->>'date')::date, CURRENT_DATE),
        v_customer_id, p_invoice->>'customer_name',
        v_supplier_id, p_invoice->>'supplier_name',
        v_items, v_computed_subtotal, v_discount, v_total,
        v_cash, v_transfer, v_card, v_used_bal,
        v_paid, v_remaining, v_change,
        COALESCE(p_invoice->>'payment_method', 'cash'),
        v_status,
        p_invoice->>'notes',
        auth.uid(),
        p_invoice->>'device_id',
        v_idempotency,
        NOW()
    );

    IF v_status <> 'held' THEN
        v_sign := CASE
            WHEN v_type = 'sale'            THEN -1
            WHEN v_type = 'purchase'        THEN  1
            WHEN v_type = 'return_sale'     THEN  1
            WHEN v_type = 'return_purchase' THEN -1
            ELSE 0
        END;

        IF v_sign <> 0 THEN
            FOR v_item IN
                SELECT * FROM jsonb_array_elements(v_items)
                ORDER BY COALESCE(value->>'productId', value->>'product_id')
            LOOP
                PERFORM apply_stock_delta(
                    (COALESCE(v_item->>'productId', v_item->>'product_id'))::uuid,
                    COALESCE(v_item->>'unitName', v_item->>'unit_name'),
                    v_sign * (COALESCE((v_item->>'quantity')::numeric, 0)),
                    v_type,
                    v_invoice_id, 'invoice', NULL,
                    p_invoice->>'device_id'
                );
            END LOOP;
        END IF;
    END IF;

    IF v_customer_id IS NOT NULL AND v_type IN ('sale','return_sale') THEN
        SELECT balance INTO v_old_bal FROM parties
         WHERE id = v_customer_id AND tenant_id = v_tenant FOR UPDATE;

        IF FOUND THEN
            IF v_type = 'sale' THEN
                v_new_bal := v_old_bal - v_remaining - v_used_bal;
            ELSE
                v_new_bal := v_old_bal + v_total;
            END IF;

            UPDATE parties
               SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
             WHERE id = v_customer_id;
        END IF;
    END IF;

    IF v_supplier_id IS NOT NULL AND v_type IN ('purchase','return_purchase') THEN
        SELECT balance INTO v_old_bal FROM parties
         WHERE id = v_supplier_id AND tenant_id = v_tenant FOR UPDATE;

        IF FOUND THEN
            IF v_type = 'purchase' THEN
                v_new_bal := v_old_bal + (v_total - v_paid);
            ELSE
                v_new_bal := v_old_bal - v_total;
            END IF;

            UPDATE parties
               SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
             WHERE id = v_supplier_id;
        END IF;
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'id', v_invoice_id,
        'invoice_number', v_invoice_number
    );
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_my_company(p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user_id    uuid;
  v_company_id uuid;
begin
  -- ---- 1) Identity ----
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Not authenticated'
      using errcode = '42501';
  end if;

  -- ---- 2) Input validation ----
  if p_name is null or char_length(trim(p_name)) < 1 then
    raise exception 'Company name is required'
      using errcode = '22023';
  end if;

  if char_length(trim(p_name)) > 200 then
    raise exception 'Company name is too long (max 200 characters)'
      using errcode = '22023';
  end if;

  -- ---- 3) Idempotency guard ----
  -- One owned company per user through this RPC. Team members who join via
  -- an invitation keep using the invite flow, not this function.
  if exists (
    select 1
      from public.company_members
     where user_id    = v_user_id
       and role       = 'owner'
       and is_active  = true
  ) then
    raise exception 'User already owns a company'
      using errcode = '23505';
  end if;

  -- ---- 4) Verified identity ----
  -- صاحب الشركة لازم بريده متأكد. الشرط على email_confirmed_at مش على
  -- المزوّد: جوجل بيرجّع البريد متأكد دايمًا، والإيميل/باسورد بيبقى متأكد
  -- بعد لينك التأكيد. الشرط على المزوّد غلط بعد ربط الحسابين، لأن الحساب
  -- الواحد بيبقى فيه identity جوجل وidentity إيميل.
  if not exists (
    select 1
      from auth.users u
     where u.id = v_user_id
       and u.email_confirmed_at is not null
  ) then
    raise exception 'Email is not confirmed yet'
      using errcode = '42501';
  end if;

  -- ---- 5) Create the company ----
  insert into public.companies (name)
  values (trim(p_name))
  returning id into v_company_id;

  -- ---- 6) Owner membership ----
  insert into public.company_members (company_id, user_id, role)
  values (v_company_id, v_user_id, 'owner');

  -- ---- 7) Default branch ----
  -- The POS and most flows require at least one active branch. We create a
  -- sensible default so the user is immediately productive.
  insert into public.branches (company_id, name)
  values (v_company_id, 'الفرع الرئيسي');

  return v_company_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_my_tenant(p_tenant_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant_id UUID;
    v_user_id UUID;
    v_existing_tenant UUID;
    v_profile_exists BOOLEAN;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated' USING errcode='P0001';
    END IF;

    IF p_tenant_name IS NULL OR length(trim(p_tenant_name)) = 0 THEN
        RAISE EXCEPTION 'Tenant name required' USING errcode='P0004';
    END IF;

    SELECT EXISTS (SELECT 1 FROM profiles WHERE id = v_user_id)
      INTO v_profile_exists;

    IF NOT v_profile_exists THEN
        RAISE EXCEPTION 'User profile not found. Try again in a moment.'
            USING errcode='P0004';
    END IF;

    SELECT tenant_id INTO v_existing_tenant FROM profiles WHERE id = v_user_id;
    IF v_existing_tenant IS NOT NULL THEN
        RAISE EXCEPTION 'User already has a tenant' USING errcode='P0004';
    END IF;

    INSERT INTO tenants (name) VALUES (trim(p_tenant_name))
    RETURNING id INTO v_tenant_id;

    UPDATE profiles
       SET tenant_id = v_tenant_id,
           role = 'admin',
           updated_at = NOW()
     WHERE id = v_user_id;

    INSERT INTO settings (tenant_id, data) VALUES (v_tenant_id, '{}'::jsonb)
    ON CONFLICT (tenant_id) DO NOTHING;

    RETURN v_tenant_id;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_offline_customer_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_customer_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check (deny-list aware) ------------------------------
  if not public.has_permission(
    p_company_id,
    'customers.record_payment'
  ) then
    raise exception 'Permission denied: % lacks customers.record_payment',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.customer_payments
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;

  if v_customer_id is null then
    raise exception 'customer_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.customers
     where id = v_customer_id
       and company_id = p_company_id
  ) then
    raise exception 'Customer % not found in company %',
      v_customer_id, p_company_id
      using errcode = '23503';
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.customer_payments (
    company_id, customer_id, amount, method, reference, notes,
    created_by, client_uuid
  )
  values (
    p_company_id,
    v_customer_id,
    v_amount,
    v_method,
    nullif(p_payload->>'reference', ''),
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_offline_expense(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_branch_id uuid;
  v_category_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check -----------------------------------------------
  if not public.has_permission(p_company_id, 'expenses.manage') then
    raise exception 'Permission denied: % lacks expenses.manage',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.expenses
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_branch_id := nullif(p_payload->>'branch_id', '')::uuid;
  if v_branch_id is null then
    raise exception 'branch_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.branches
     where id = v_branch_id
       and company_id = p_company_id
  ) then
    raise exception 'Branch % not found in company %',
      v_branch_id, p_company_id
      using errcode = '23503';
  end if;

  v_category_id := nullif(p_payload->>'category_id', '')::uuid;
  if v_category_id is not null then
    if not exists (
      select 1 from public.cash_categories
       where id = v_category_id
         and company_id = p_company_id
    ) then
      raise exception 'Category % not found in company %',
        v_category_id, p_company_id
        using errcode = '23503';
    end if;
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'payment_method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.expenses (
    company_id, branch_id, category_id, amount, expense_date,
    payment_method, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    v_branch_id,
    v_category_id,
    v_amount,
    coalesce((p_payload->>'expense_date')::timestamptz, now()),
    v_method,
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_offline_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_sale_id uuid;
  v_subtotal numeric(15,4) := 0;
  v_discount numeric(15,4);
  v_tax numeric(15,4);
  v_paid numeric(15,4);
  v_total numeric(15,4);
  v_payment_method text;
  v_item jsonb;
  v_pay jsonb;
  v_leg numeric(15,4);
  v_qty numeric(15,4);
  v_price numeric(15,4);
  v_branch_id uuid;
  v_customer_id uuid;
  v_product_id uuid;
  v_unit_id uuid;
begin
  -- Membership check.
  if not exists (
    select 1 from public.company_members cm
     where cm.company_id = p_company_id
       and cm.user_id = auth.uid()
       and cm.is_active = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- Idempotency.
  select id into v_existing
  from public.sales
  where company_id = p_company_id
    and client_uuid = p_client_uuid
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- الفرع والعميل لازم يكونوا من نفس الشركة.
  v_branch_id := nullif(p_payload->>'branch_id', '')::uuid;
  if v_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.branches b
     where b.id = v_branch_id and b.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = 'P0001';
  end if;

  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  if v_customer_id is not null and not exists (
    select 1 from public.customers c
     where c.id = v_customer_id and c.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: العميل لا ينتمي للشركة' using errcode = 'P0001';
  end if;

  -- Extract header values.
  v_discount := coalesce((p_payload->>'discount')::numeric, 0);
  v_tax      := coalesce((p_payload->>'tax_amount')::numeric, 0);
  v_paid     := coalesce((p_payload->>'paid_amount')::numeric, 0);
  v_payment_method := nullif(p_payload->>'payment_method', '');

  -- البنود: مش فاضية، كمية > 0، الصنف والوحدة من الشركة، والسعر جوه الحدود.
  if p_payload->'items' is null
     or jsonb_typeof(p_payload->'items') <> 'array'
     or jsonb_array_length(p_payload->'items') = 0 then
    raise exception 'VALIDATION_FAILED: قائمة العناصر فارغة' using errcode = 'P0001';
  end if;

  for v_item in
    select * from jsonb_array_elements(p_payload->'items')
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_unit_id    := nullif(v_item->>'unit_id', '')::uuid;
    v_qty        := nullif(v_item->>'quantity', '')::numeric;
    v_price      := nullif(v_item->>'unit_price', '')::numeric;

    if v_qty is null or v_qty <= 0 then
      raise exception 'VALIDATION_FAILED: الكمية يجب أن تكون أكبر من صفر (product=%)', v_product_id
        using errcode = 'P0001';
    end if;

    if v_unit_id is null then
      raise exception 'VALIDATION_FAILED: unit_id مطلوب في كل بند (product=%)', v_product_id
        using errcode = 'P0001';
    end if;

    if not exists (
      select 1 from public.products p
       where p.id = v_product_id and p.company_id = p_company_id
    ) then
      raise exception 'VALIDATION_FAILED: المنتج % لا ينتمي للشركة', v_product_id
        using errcode = 'P0001';
    end if;

    perform public.assert_sale_item_price(
      p_company_id, v_product_id, v_unit_id, v_price
    );

    v_subtotal := v_subtotal + (v_qty * v_price);
  end loop;

  if v_discount < 0 or v_discount > v_subtotal then
    raise exception 'VALIDATION_FAILED: الخصم % خارج 0..%', v_discount, v_subtotal
      using errcode = 'P0001';
  end if;

  if v_tax < 0 then
    raise exception 'VALIDATION_FAILED: الضريبة لا يمكن أن تكون سالبة' using errcode = 'P0001';
  end if;

  if v_paid < 0 then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع لا يمكن أن يكون سالبًا' using errcode = 'P0001';
  end if;

  v_total := v_subtotal - v_discount + v_tax;

  if v_total < 0 then
    raise exception 'VALIDATION_FAILED: الإجمالي بعد الخصم سالب' using errcode = 'P0001';
  end if;

  -- رسالة مفهومة بدل خرق القيد العام: التطبيق بيعرض رسالة P0001 العربي زي ما هي.
  if v_paid > v_total then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع % أكبر من إجمالي الفاتورة %',
      v_paid, v_total
      using errcode = 'P0001';
  end if;

  -- المسودة بتتكتب بمدفوع صفر: البنود لسه ما اتكتبتش، وكل بند بيقلّل
  -- `subtotal` المؤقت (تريجر recompute_sale_totals)، فمدفوع مقدماً كان
  -- بيخرق sales_paid_amount_not_exceeding_total من أول بند.
  insert into public.sales (
    company_id, branch_id, customer_id, sale_date, status,
    subtotal, discount, tax_amount, total, paid_amount,
    payment_status, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    v_branch_id,
    v_customer_id,
    coalesce((p_payload->>'sale_date')::timestamptz, now()),
    'draft',
    v_subtotal, v_discount, v_tax, v_total, 0,
    'unpaid',
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  -- Insert items — كل بند بمعرّف صنفه ووحدته.
  for v_item in
    select * from jsonb_array_elements(p_payload->'items')
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_unit_id    := nullif(v_item->>'unit_id', '')::uuid;
    v_qty        := coalesce((v_item->>'quantity')::numeric, 0);
    v_price      := coalesce((v_item->>'unit_price')::numeric, 0);

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      v_product_id,
      v_unit_id,
      v_qty, v_price, (v_qty * v_price),
      nullif(v_item->>'notes', '')
    );
  end loop;

  -- Payment legs, still on the draft: the confirmation below records them.
  for v_pay in
    select * from jsonb_array_elements(
      coalesce(p_payload->'payments', '[]'::jsonb)
    )
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      coalesce(nullif(v_pay->>'payment_method', ''), 'cash'),
      auth.uid()
    );
  end loop;

  if v_paid > 0 and v_payment_method is not null
     and jsonb_array_length(coalesce(p_payload->'payments', '[]'::jsonb)) = 0 then
    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_paid,
      v_payment_method,
      auth.uid()
    );
  end if;

  -- المدفوع بعد ما البنود اتكتبت والإجمالي بقى كامل. تريجر sales بيحسب
  -- payment_status من المدفوع/الإجمالي، فمش محتاجين نكتبها هنا.
  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  -- Confirm — fires stock, cash, and customer-balance triggers.
  update public.sales
  set status = 'confirmed',
      confirmed_at = now()
  where id = v_sale_id;

  return v_sale_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_offline_supplier_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_supplier_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check -----------------------------------------------
  if not public.has_permission(p_company_id, 'payments.record') then
    raise exception 'Permission denied: % lacks payments.record',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.supplier_payments
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_supplier_id := nullif(p_payload->>'supplier_id', '')::uuid;

  if v_supplier_id is null then
    raise exception 'supplier_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.suppliers
     where id = v_supplier_id
       and company_id = p_company_id
  ) then
    raise exception 'Supplier % not found in company %',
      v_supplier_id, p_company_id
      using errcode = '23503';
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.supplier_payments (
    company_id, supplier_id, amount, method, reference, notes,
    created_by, client_uuid
  )
  values (
    p_company_id,
    v_supplier_id,
    v_amount,
    v_method,
    nullif(p_payload->>'reference', ''),
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_purchase_invoice(p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_invoice_id UUID;
BEGIN
    v_invoice_id := COALESCE((p_data->>'id')::UUID, gen_random_uuid());

    INSERT INTO invoices (
        id, tenant_id, invoice_number, type, date,
        "supplierId", items,
        subtotal, discount, total,
        cash_paid, transfer_paid, paid, remaining,
        status, notes, created_by
    ) VALUES (
        v_invoice_id,
        (p_data->>'tenant_id')::UUID,
        p_data->>'invoice_number',
        'purchase',
        COALESCE((p_data->>'date')::DATE, CURRENT_DATE),
        NULLIF(p_data->>'supplierId', '')::UUID,
        COALESCE(p_data->'items', '[]'::jsonb),
        COALESCE((p_data->>'subtotal')::NUMERIC, 0),
        COALESCE((p_data->>'discount')::NUMERIC, 0),
        COALESCE((p_data->>'total')::NUMERIC, 0),
        COALESCE((p_data->>'cash_paid')::NUMERIC, 0),
        COALESCE((p_data->>'transfer_paid')::NUMERIC, 0),
        COALESCE((p_data->>'paid')::NUMERIC, 0),
        COALESCE((p_data->>'remaining')::NUMERIC, 0),
        COALESCE(p_data->>'status', 'paid'),
        p_data->>'notes',
        (p_data->>'created_by')::UUID
    );

    RETURN jsonb_build_object('success', true, 'id', v_invoice_id, 'invoice_number', p_data->>'invoice_number');
EXCEPTION WHEN OTHERS THEN
    RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_purchase_return(p_company_id uuid, p_branch_id uuid, p_supplier_id uuid, p_purchase_id uuid, p_return_date date, p_items jsonb, p_refund_method text DEFAULT 'credit'::text, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor        uuid := auth.uid();
  v_year         integer := extract(year from coalesce(p_return_date, current_date))::integer;
  v_seq          integer;
  v_number       text;
  v_return_id    uuid;
  v_item         jsonb;
  v_purchase_item public.purchase_items;
  v_qty          numeric(15,4);
  v_cost         numeric(15,4);
  v_already      numeric(15,4);
  v_total        numeric(15,4) := 0;
  v_warehouse_id uuid;
  v_account_id   uuid;
  v_account_type text;
begin
  if v_actor is null then
    raise exception using errcode = 'P0001', message = 'not_authenticated';
  end if;

  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception using errcode = 'P0001', message = 'permission_denied';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception using errcode = 'P0001', message = 'return_without_items';
  end if;

  if coalesce(p_refund_method, 'credit') not in ('credit', 'cash', 'card') then
    raise exception using errcode = 'P0001', message = 'invalid_refund_method';
  end if;

  -- مخزن المرتجع = مخزن فاتورة الشراء نفسها. البضاعة اللي رجعت خرجت من
  -- المخزن اللي اتعمرت فيه، مش من أول مخزن في الفرع. ولو الفاتورة قديمة
  -- وملهاش مخزن، بنقع على الافتراضي للفرع.
  if p_purchase_id is not null then
    select p.warehouse_id into v_warehouse_id
      from public.purchases p
     where p.id = p_purchase_id
       and p.company_id = p_company_id;
  end if;

  if v_warehouse_id is null then
    select w.id into v_warehouse_id
      from public.warehouses w
     where w.company_id = p_company_id
       and w.branch_id = p_branch_id
       and w.kind = 'main'
       and w.is_active is not false
     order by w.is_default desc, w.created_at
     limit 1;
  end if;

  if v_warehouse_id is null then
    raise exception using errcode = 'P0001', message = 'no_main_warehouse';
  end if;

  -- رقم المرتجع
  insert into public.company_invoice_counters (company_id, year, last_purchase_return_number)
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_purchase_return_number =
          coalesce(public.company_invoice_counters.last_purchase_return_number, 0) + 1,
        updated_at = now()
  returning last_purchase_return_number into v_seq;

  v_number := format('PRET-%s-%s', v_year, lpad(v_seq::text, 4, '0'));

  insert into public.purchase_returns (
    company_id, branch_id, supplier_id, purchase_id, return_number,
    return_date, refund_method, notes, status, created_by
  ) values (
    p_company_id, p_branch_id, p_supplier_id, p_purchase_id, v_number,
    coalesce(p_return_date, current_date), coalesce(p_refund_method, 'credit'),
    nullif(btrim(coalesce(p_notes, '')), ''), 'confirmed', v_actor
  )
  returning id into v_return_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    v_qty := (v_item->>'quantity')::numeric;

    if v_qty is null or v_qty <= 0 then
      raise exception using errcode = 'P0001', message = 'invalid_return_quantity';
    end if;

    v_cost := null;

    -- تكلفة الشراء الأصلية من بند الفاتورة، والتحقق من الكمية.
    if nullif(btrim(coalesce(v_item->>'purchase_item_id', '')), '') is not null then
      select * into v_purchase_item
        from public.purchase_items
       where id = (v_item->>'purchase_item_id')::uuid
         and company_id = p_company_id;

      if v_purchase_item.id is null then
        raise exception using errcode = 'P0001', message = 'purchase_item_not_found';
      end if;

      select coalesce(sum(pri.quantity), 0) into v_already
        from public.purchase_return_items pri
        join public.purchase_returns pr on pr.id = pri.return_id
       where pri.purchase_item_id = v_purchase_item.id
         and pr.status = 'confirmed';

      if v_already + v_qty > v_purchase_item.quantity then
        raise exception using
          errcode = 'P0001',
          message = 'return_exceeds_purchased',
          detail  = format('purchased %s, already returned %s, asked %s',
                           v_purchase_item.quantity, v_already, v_qty);
      end if;

      v_cost := v_purchase_item.unit_cost;
    end if;

    -- لو مفيش بند فاتورة، التكلفة لازم تيجي من الطلب صراحةً.
    if v_cost is null then
      v_cost := (v_item->>'unit_cost')::numeric;
      if v_cost is null then
        raise exception using errcode = 'P0001', message = 'unit_cost_required';
      end if;
    end if;

    insert into public.purchase_return_items (
      company_id, return_id, purchase_item_id, product_id, unit_id,
      quantity, unit_cost, line_total, notes
    ) values (
      p_company_id, v_return_id,
      nullif(btrim(coalesce(v_item->>'purchase_item_id', '')), '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty, v_cost, v_qty * v_cost,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );

    v_total := v_total + (v_qty * v_cost);

    -- حركة المخزون: سالبة زي sale_out.
    insert into public.stock_movements (
      company_id, branch_id, product_id, movement_type, quantity,
      unit_cost, reference_type, reference_id, notes, created_by, unit_id, warehouse_id
    ) values (
      p_company_id, p_branch_id, (v_item->>'product_id')::uuid, 'return_out', -v_qty,
      v_cost, 'purchase_return', v_return_id, 'مرتجع شراء ' || v_number, v_actor,
      (v_item->>'unit_id')::uuid, v_warehouse_id
    );
  end loop;

  update public.purchase_returns
     set subtotal = v_total, total = v_total, updated_at = now()
   where id = v_return_id;

  -- الاسترداد النقدي: فلوس بترجع لنا، فحركة `in` على حساب النوع المطلوب.
  if coalesce(p_refund_method, 'credit') in ('cash', 'card') then
    v_account_type := case when p_refund_method = 'cash' then 'cash' else 'card' end;
    v_account_id := public.cash_default_account_id(p_company_id, v_account_type);
    if v_account_id is null then
      raise exception using errcode = 'P0001', message = 'no_cash_account';
    end if;

    insert into public.cash_transactions (
      company_id, branch_id, account_id, direction, amount,
      source_type, source_id, reference, notes, transaction_date, recorded_by
    ) values (
      p_company_id, p_branch_id, v_account_id, 'in', v_total,
      'purchase_return', v_return_id, 'مرتجع شراء ' || v_number,
      'استرداد من مورد', coalesce(p_return_date, current_date)::timestamptz, v_actor
    );
  end if;

  return v_return_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_purchase_with_payment(p_company_id uuid, p_branch_id uuid, p_supplier_id uuid, p_purchase_date date, p_items jsonb, p_discount numeric DEFAULT 0, p_tax_amount numeric DEFAULT 0, p_paid_amount numeric DEFAULT 0, p_payment_method text DEFAULT 'cash'::text, p_notes text DEFAULT NULL::text, p_invoice_number text DEFAULT NULL::text, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor        uuid := auth.uid();
  v_warehouse_id uuid;
  v_invoice      text;
  v_purchase_id  uuid;
  v_item         jsonb;
  v_paid         numeric(15,4) := coalesce(p_paid_amount, 0);
  v_total        numeric(15,4);
begin
  if v_actor is null then
    raise exception using errcode = 'P0001', message = 'not_authenticated';
  end if;

  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception using errcode = 'P0001', message = 'permission_denied';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception using errcode = 'P0001', message = 'purchase_without_items';
  end if;

  if v_paid < 0 then
    raise exception using errcode = 'P0001', message = 'paid_amount_negative';
  end if;

  v_invoice := nullif(btrim(coalesce(p_invoice_number, '')), '');
  if v_invoice is null then
    v_invoice := public.next_purchase_invoice_number(p_company_id);
  end if;

  -- مخزن الفاتورة: اللي الكاشير اختاره، وإلا الافتراضي للفرع. لازم يتحدد قبل
  -- التأكيد لأن حركة المخزون بتتكتب وقتها.
  if p_warehouse_id is not null then
    select w.id into v_warehouse_id
      from public.warehouses w
     where w.id = p_warehouse_id
       and w.company_id = p_company_id
       and w.kind = 'main'
       and w.is_active is not false
       and (w.branch_id = p_branch_id or w.branch_id is null);

    if v_warehouse_id is null then
      raise exception using errcode = '22023', message = 'invalid_warehouse';
    end if;
  else
    select w.id into v_warehouse_id
      from public.warehouses w
     where w.company_id = p_company_id
       and w.branch_id = p_branch_id
       and w.kind = 'main'
       and w.is_active is not false
     order by w.is_default desc, w.created_at
     limit 1;
  end if;

  insert into public.purchases (
    company_id, branch_id, supplier_id, purchase_date, invoice_number,
    discount, tax_amount, paid_amount, payment_method, notes, status, created_by,
    warehouse_id
  ) values (
    p_company_id, p_branch_id, p_supplier_id, p_purchase_date, v_invoice,
    coalesce(p_discount, 0), coalesce(p_tax_amount, 0), 0,
    coalesce(p_payment_method, 'cash'),
    nullif(btrim(coalesce(p_notes, '')), ''), 'draft', v_actor,
    v_warehouse_id
  )
  returning id into v_purchase_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    insert into public.purchase_items (
      company_id, purchase_id, product_id, unit_id,
      quantity, unit_cost, line_total, notes
    ) values (
      p_company_id,
      v_purchase_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_cost')::numeric,
      (v_item->>'quantity')::numeric * (v_item->>'unit_cost')::numeric,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  select total into v_total from public.purchases where id = v_purchase_id;

  if v_paid > coalesce(v_total, 0) then
    raise exception using
      errcode = 'P0001',
      message = 'paid_amount_exceeds_total',
      detail  = format('paid %s > total %s', v_paid, v_total);
  end if;

  if v_paid > 0 then
    insert into public.supplier_payments (
      company_id, supplier_id, purchase_id, amount, payment_method,
      payment_date, notes, created_by
    ) values (
      p_company_id, p_supplier_id, v_purchase_id, v_paid,
      coalesce(p_payment_method, 'cash'), p_purchase_date,
      'دفعة عند الإنشاء', v_actor
    );

    update public.purchases
       set paid_amount = v_paid
     where id = v_purchase_id;
  end if;

  update public.purchases
     set status = 'confirmed'
   where id = v_purchase_id;

  return v_purchase_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_customer(p_company_id uuid, p_name text, p_phone text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_client_uuid uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
begin
  -- نفس فحص العضوية اللي الدوال التانية بتعمله: الغلاف security definer
  -- عشان يقدر يبص على الصف الموجود حتى لو RLS مخبية عن المستخدم، فمينفعش
  -- يبقى باب خلفي.
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_client_uuid is not null then
    select id into v_existing
    from public.customers
    where company_id = p_company_id
      and client_uuid = p_client_uuid
    limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    perform set_config('app.client_uuid', coalesce(p_client_uuid::text, ''), true);
    v_id := public.create_rep_customer_inner(
      p_company_id, p_name, p_phone, p_address
    );
    perform set_config('app.client_uuid', '', true);

    return v_id;
  exception
    -- طلبين بنفس المفتاح في نفس اللحظة: واحد فيهم كسب، والتاني بياخد صفه.
    when unique_violation then
      perform set_config('app.client_uuid', '', true);
      if p_client_uuid is null then
        raise;
      end if;
      select id into v_existing
      from public.customers
      where company_id = p_company_id
        and client_uuid = p_client_uuid
      limit 1;
      if v_existing is null then
        raise;
      end if;
      return v_existing;
  end;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_customer_inner(p_company_id uuid, p_name text, p_phone text DEFAULT NULL::text, p_address text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_customer_id uuid;
begin
  -- 1. Security check
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- 2. Validate name
  if p_name is null or trim(p_name) = '' then
    raise exception 'Customer name cannot be empty' using errcode = '22023';
  end if;

  -- 3. Insert
  insert into public.customers (
    company_id, name, phone, address, balance, is_active, created_at, updated_at
  ) values (
    p_company_id, trim(p_name), nullif(trim(p_phone), ''), nullif(trim(p_address), ''), 0, true, now(), now()
  )
  returning id into v_customer_id;

  return v_customer_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_customer_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_sales_rep_id uuid;
  v_payment_id   uuid;
begin
  -- Resolve current user's active sales_rep in this company (if any)
  select sr.id into v_sales_rep_id
    from public.sales_reps sr
   where sr.company_id = p_company_id
     and sr.user_id    = auth.uid()
     and sr.is_active  = true
   limit 1;

  -- Delegate to the canonical function (all checks live there)
  v_payment_id := public.create_offline_customer_payment(
    p_company_id, p_client_uuid, p_payload
  );

  -- Tag with sales_rep_id (no-op if already tagged by a previous call)
  if v_sales_rep_id is not null then
    update public.customer_payments
       set sales_rep_id = v_sales_rep_id
     where id = v_payment_id
       and sales_rep_id is null;
  end if;

  return v_payment_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_rep_id uuid; v_rep_branch uuid; v_rep_active boolean; v_sale_id uuid; v_payload jsonb := p_payload;
begin
  select sr.id, sr.branch_id, sr.is_active into v_rep_id, v_rep_branch, v_rep_active
  from public.sales_reps sr where sr.company_id = p_company_id and sr.user_id = auth.uid() limit 1;

  if v_rep_id is null or v_rep_active is distinct from true then
    raise exception 'PERMISSION_DENIED: حساب مندوب غير صالح' using errcode = '42501';
  end if;

  if (v_payload->>'branch_id') is null or (v_payload->>'branch_id') = '' then
    v_payload := jsonb_set(v_payload, '{branch_id}', to_jsonb(v_rep_branch::text));
  end if;

  v_payload := jsonb_set(v_payload, '{sales_rep_id}', to_jsonb(v_rep_id::text));

  -- بيعة مندوب: التريجر aa_sales_fill_rep_id يكتب sales_rep_id، وحركة المخزون
  -- تروح مخزن العهدة.
  perform set_config('hesaby.rep_sale', 'on', true);

  v_sale_id := public.create_offline_sale(p_company_id, p_client_uuid, v_payload);

  update public.sales set sales_rep_id = v_rep_id where id = v_sale_id and sales_rep_id is null;
  return v_sale_id;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_sale_return(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_sales_rep_id uuid;
  v_existing     uuid;
  v_return_id    uuid;
  v_sale_id      uuid;
  v_customer_id  uuid;
  v_refund       text;
  v_notes        text;
  v_branch_id    uuid;
  v_item         jsonb;
  v_status       text;
  v_items_count  int;
begin
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %', p_company_id
      using errcode = '42501';
  end if;

  if not public.has_permission(p_company_id, 'sales.create') then
    raise exception 'Permission denied: % lacks sales.create', auth.uid()
      using errcode = '42501';
  end if;

  select sr.id into v_sales_rep_id
    from public.sales_reps sr
   where sr.company_id = p_company_id
     and sr.user_id    = auth.uid()
     and sr.is_active  = true
   limit 1;

  if v_sales_rep_id is null then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  select id into v_existing
    from public.sale_returns
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;
  if v_existing is not null then
    return v_existing;
  end if;

  v_sale_id     := nullif(p_payload->>'sale_id', '')::uuid;
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  v_refund      := coalesce(p_payload->>'refund_method', 'credit_note');
  v_notes       := nullif(p_payload->>'notes', '');

  if v_refund not in ('credit_note', 'cash') then
    raise exception 'Invalid refund_method: %', v_refund
      using errcode = '22023';
  end if;

  if v_sale_id is not null then
    select s.branch_id, s.customer_id
      into v_branch_id, v_customer_id
      from public.sales s
     where s.id = v_sale_id
       and s.company_id = p_company_id;
    if v_branch_id is null then
      raise exception 'Sale % not found in company %', v_sale_id, p_company_id
        using errcode = '23503';
    end if;
  else
    select sr.branch_id into v_branch_id
      from public.sales_reps sr
     where sr.id = v_sales_rep_id;
    if v_branch_id is null then
      raise exception 'Rep has no branch assigned'
        using errcode = '23503';
    end if;
  end if;

  if v_refund = 'credit_note' and v_customer_id is null then
    raise exception 'credit_note refund requires a customer'
      using errcode = '23514';
  end if;

  select jsonb_array_length(coalesce(p_payload->'items', '[]'::jsonb))
    into v_items_count;
  if v_items_count = 0 then
    raise exception 'Return must contain at least one item'
      using errcode = '22023';
  end if;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, customer_id,
    status, refund_method, notes,
    created_by, sales_rep_id, client_uuid
  ) values (
    p_company_id, v_branch_id, v_sale_id, v_customer_id,
    'draft', v_refund, v_notes,
    auth.uid(), v_sales_rep_id, p_client_uuid
  )
  returning id into v_return_id;

  for v_item in select * from jsonb_array_elements(p_payload->'items')
  loop
    insert into public.sale_return_items (
      company_id, return_id,
      sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total,
      notes
    ) values (
      p_company_id, v_return_id,
      nullif(v_item->>'sale_item_id', '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_price')::numeric,
      (v_item->>'quantity')::numeric * (v_item->>'unit_price')::numeric,
      nullif(v_item->>'notes', '')
    );
  end loop;

  update public.sale_returns
     set status = 'confirmed'
   where id = v_return_id;

  select status into v_status
    from public.sale_returns
   where id = v_return_id;
  if v_status != 'confirmed' then
    raise exception 'Failed to confirm return % (status: %)', v_return_id, v_status
      using errcode = '23514';
  end if;

  return v_return_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_sale_return_v2(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing_id  uuid;
  v_return_id    uuid;
  v_customer_id  uuid;
  v_refund       text;
  v_total        numeric;
  v_old_balance  numeric;
  v_new_balance  numeric;
begin
  -- ── 0) Idempotency: لو الـ uuid مستخدم، ارجع فورًا بلا تصحيح ──
  select id into v_existing_id
    from public.sale_returns
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing_id is not null then
    return v_existing_id;
  end if;

  -- ── 1) صلاحيات (نفس منطق create_rep_sale_return) ──
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %', p_company_id
      using errcode = '42501';
  end if;

  if not public.has_permission(p_company_id, 'sales.create') then
    raise exception 'Permission denied: % lacks sales.create', auth.uid()
      using errcode = '42501';
  end if;

  -- ── 2) اقرأ البيانات المطلوبة من الـ payload ──
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  v_refund      := coalesce(p_payload->>'refund_method', 'credit_note');

  -- ── 3) اقرأ الرصيد القديم (فقط credit_note + عميل) ──
  if v_refund = 'credit_note' and v_customer_id is not null then
    select balance into v_old_balance
      from public.customers
     where id = v_customer_id
       and company_id = p_company_id;

    if v_old_balance is null then
      raise exception 'Customer % not found in company %', v_customer_id, p_company_id
        using errcode = '23503';
    end if;
  end if;

  -- ── 4) استدعِ الدالة القديمة كما هي ──
  v_return_id := public.create_rep_sale_return(
    p_company_id  => p_company_id,
    p_client_uuid => p_client_uuid,
    p_payload     => p_payload
  );

  -- ── 5) اقرأ الإجمالي الفعلي بعد الـ triggers ──
  select total into v_total
    from public.sale_returns
   where id = v_return_id
     and company_id = p_company_id;

  -- ── 6) تصحيح جراحي للرصيد لو الـ trigger قيّده ──
  if v_refund = 'credit_note'
     and v_customer_id is not null
     and v_total is not null
     and v_total > 0 then
    v_new_balance := v_old_balance - v_total;

    if v_new_balance < 0 then
      -- الشرط balance > v_new_balance: لا يرفع رصيدًا أبدًا
      update public.customers
         set balance = v_new_balance
       where id = v_customer_id
         and company_id = p_company_id
         and balance > v_new_balance;
    end if;
  end if;

  return v_return_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_visit(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid DEFAULT NULL::uuid, p_purpose text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric, p_client_uuid uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
begin
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_client_uuid is not null then
    select id into v_existing
    from public.sales_rep_visits
    where company_id = p_company_id
      and client_uuid = p_client_uuid
    limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    perform set_config('app.client_uuid', coalesce(p_client_uuid::text, ''), true);
    v_id := public.create_rep_visit_inner(
      p_company_id, p_sales_rep_id, p_customer_id, p_purpose, p_notes,
      p_latitude, p_longitude
    );
    perform set_config('app.client_uuid', '', true);

    return v_id;
  exception
    when unique_violation then
      perform set_config('app.client_uuid', '', true);
      if p_client_uuid is null then
        raise;
      end if;
      select id into v_existing
      from public.sales_rep_visits
      where company_id = p_company_id
        and client_uuid = p_client_uuid
      limit 1;
      if v_existing is null then
        raise;
      end if;
      return v_existing;
  end;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_visit_inner(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid, p_purpose text, p_notes text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_id uuid;
begin
  if not exists (
    select 1 from public.sales_reps sr
     where sr.id        = p_sales_rep_id
       and sr.company_id = p_company_id
       and sr.user_id   = auth.uid()
       and sr.is_active = true
  ) then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  insert into public.sales_rep_visits (
    company_id, sales_rep_id, customer_id,
    purpose, notes, latitude, longitude
  ) values (
    p_company_id, p_sales_rep_id, p_customer_id,
    p_purpose, p_notes, p_latitude, p_longitude
  )
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_rep_visit_v2(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid DEFAULT NULL::uuid, p_purpose text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric, p_client_uuid uuid DEFAULT NULL::uuid, p_outcome text DEFAULT NULL::text, p_plan_id uuid DEFAULT NULL::uuid, p_sale_id uuid DEFAULT NULL::uuid, p_payment_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id       uuid;
begin
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id = auth.uid()
       and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.sales_reps sr
     where sr.id = p_sales_rep_id
       and sr.company_id = p_company_id
       and sr.user_id = auth.uid()
       and sr.is_active = true
  ) then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  -- نفس عملية الأوفلاين مرتين = صف واحد.
  if p_client_uuid is not null then
    select v.id into v_existing
      from public.sales_rep_visits v
     where v.company_id = p_company_id
       and v.client_uuid = p_client_uuid
     limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  insert into public.sales_rep_visits (
    company_id, sales_rep_id, customer_id, purpose, notes,
    latitude, longitude, client_uuid, outcome, plan_id, sale_id, payment_id
  ) values (
    p_company_id, p_sales_rep_id, p_customer_id, coalesce(p_purpose, 'general'),
    p_notes, p_latitude, p_longitude, p_client_uuid, p_outcome, p_plan_id,
    p_sale_id, p_payment_id
  )
  returning id into v_id;

  -- أول زيارة للعميل بتثبت إحداثياته، فالخطة تترتب بالأقرب من تاني يوم.
  if p_customer_id is not null
     and p_latitude is not null
     and p_longitude is not null then
    update public.customers c
       set latitude  = p_latitude,
           longitude = p_longitude
     where c.id = p_customer_id
       and c.company_id = p_company_id
       and (c.latitude is null or c.longitude is null);
  end if;

  -- الخطة بتتقفل: بالمعرّف لو اتبعت، أو بنفس العميل النهاردة.
  update public.rep_visit_plan pl
     set status = 'done',
         updated_at = now()
   where pl.company_id = p_company_id
     and pl.sales_rep_id = p_sales_rep_id
     and pl.status = 'planned'
     and (
       (p_plan_id is not null and pl.id = p_plan_id)
       or (
         p_customer_id is not null
         and pl.customer_id = p_customer_id
         and pl.plan_date = current_date
       )
     );

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE sql
 SET search_path TO 'public'
AS $function$
  select public.create_sale_draft(
    p_company_id, p_branch_id, p_customer_id, p_sale_date, p_discount,
    p_tax_amount, p_paid_amount, p_invoice_number, p_notes, p_items,
    p_payments, null
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb, p_client_uuid uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_sale_id uuid;
  v_item    jsonb;
  v_pay     jsonb;
  v_qty     numeric(15,4);
  v_price   numeric(15,4);
  v_leg     numeric(15,4);
  v_sum     numeric(15,4) := 0;
  v_paid    numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  -- Idempotency: the same save retried (network drop, double tap) must not
  -- write a second invoice. `client_uuid` comes from the caller and is unique
  -- per save attempt.
  if p_client_uuid is not null then
    select s.id into v_sale_id
      from public.sales s
     where s.company_id = p_company_id
       and s.client_uuid = p_client_uuid
     limit 1;

    if v_sale_id is not null then
      return v_sale_id;
    end if;
  end if;

  insert into public.sales (
    company_id, branch_id, customer_id, sale_date,
    discount, tax_amount, paid_amount,
    invoice_number, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    p_branch_id,
    p_customer_id,
    coalesce(p_sale_date, now()),
    coalesce(p_discount, 0),
    coalesce(p_tax_amount, 0),
    0,
    nullif(btrim(coalesce(p_invoice_number, '')), ''),
    nullif(btrim(coalesce(p_notes, '')), ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    -- حدود السعر للصنف (بند 7 من مراجعة الأمان): نفس قاعدة شاشة البيع،
    -- وبتتنفّذ في نفس مكان `create_sale_draft` القديمة — قبل كتابة البند.
    perform public.assert_sale_item_price(
      p_company_id,
      (v_item->>'product_id')::uuid,
      nullif(v_item->>'unit_id', '')::uuid,
      v_price
    );

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- Payment legs, in the same transaction as the invoice they belong to.
  -- The cash movement waits for the confirmation (section 4).
  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    -- sale_payments rejects amount <= 0; a zero leg means "nothing paid".
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid(),
      -- The shift the client says the money belongs to. The guard on
      -- cash_transactions checks it before it is used.
      nullif(btrim(coalesce(v_pay->>'shift_id', '')), '')::uuid
    );

    v_sum := v_sum + v_leg;
  end loop;

  -- With legs, the money that moved is their sum. Without legs, the caller's
  -- paid amount is all there is (paid_amount <= total needs the item total
  -- first, so this update comes last).
  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  -- منع البيع الآجل (إعداد الشركة allow_credit_sale): الباقي على العميل
  -- ممنوع لما الإعداد مقفول. الفحص هنا — بعد إدخال البنود وضبط الخصم
  -- والضريبة، لأن الإجمالي بيتحسب منهم — وقبل أي كتابة على paid_amount.
  -- الفحص في السيرفر مش في الواجهة، فأي عميل قديم أو نداء مباشر بيخضع له.
  if coalesce(v_paid, 0) < coalesce((select s.total from public.sales s where s.id = v_sale_id), 0)
     and not coalesce((select cs.allow_credit_sale
                         from public.company_settings cs
                        where cs.company_id = p_company_id), true)
  then
    raise exception 'البيع الآجل مقفول في إعدادات الشركة'
      using errcode = '42501';
  end if;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  return v_sale_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_sale_return_draft(p_company_id uuid, p_branch_id uuid, p_sale_id uuid, p_customer_id uuid, p_return_date date, p_refund_method text, p_notes text, p_items jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_return_id uuid;
  v_item      jsonb;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, customer_id,
    return_date, refund_method, notes, created_by
  )
  values (
    p_company_id, p_branch_id, p_sale_id, p_customer_id,
    p_return_date, p_refund_method,
    nullif(btrim(coalesce(p_notes, '')), ''),
    auth.uid()
  )
  returning id into v_return_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_return_id,
      nullif(v_item->>'sale_item_id', '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_price')::numeric,
      (v_item->>'line_total')::numeric,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  return v_return_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_stock_count_session(p_company_id uuid, p_branch_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_session_id uuid;
  v_is_member  boolean;
  v_has_perm   boolean;
begin
  -- (a) فحص العضوية
  v_is_member := public.is_company_member(p_company_id);
  if v_is_member is distinct from true then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- (b) فحص الصلاحية
  v_has_perm := public.has_permission(p_company_id, 'inventory.adjust');
  if v_has_perm is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  -- (c) فحص الفرع
  if not exists (
    select 1 from public.branches b
    where b.id = p_branch_id and b.company_id = p_company_id
  ) then
    raise exception 'Validation failed: branch not in company'
      using errcode = '22023';
  end if;

  -- (d) إنشاء الجلسة
  insert into public.stock_count_sessions (
    company_id, branch_id, status, notes, created_by
  ) values (
    p_company_id, p_branch_id, 'draft',
    nullif(p_notes, ''), auth.uid()
  )
  returning id into v_session_id;

  -- (e) إنشاء البنود من inventory_balances الحالية
  --     كل منتج له رصيد > 0، أو موجود في الأرصدة (حتى لو = 0).
  --     لالتقاط المنتجات التي نفدت (quantity_on_hand = 0)، نضمّن كل الأرصدة.
  insert into public.stock_count_items (
    company_id, session_id, product_id, unit_id, expected_quantity
  )
  select
    p_company_id,
    v_session_id,
    ib.product_id,
    p.default_unit_id,
    ib.quantity_on_hand
  from public.inventory_balances ib
  join public.products p
    on p.id = ib.product_id
   and p.company_id = p_company_id
  where ib.company_id = p_company_id
    and ib.branch_id  = p_branch_id;

  -- (f) ضمّن أيضًا المنتجات النشطة التي ليس لها صف في inventory_balances
  --     (لم تُسجَّل لها أي حركة بعد).
  insert into public.stock_count_items (
    company_id, session_id, product_id, unit_id, expected_quantity
  )
  select
    p_company_id,
    v_session_id,
    p.id,
    p.default_unit_id,
    0
  from public.products p
  where p.company_id = p_company_id
    and p.is_active = true
    and not exists (
      select 1 from public.stock_count_items sci
      where sci.session_id = v_session_id
        and sci.product_id = p.id
    );

  return v_session_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_stock_request(p_company_id uuid, p_items jsonb, p_sales_rep_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_id     uuid;
  v_req_id     uuid;
  v_can_create boolean;
begin
  if p_sales_rep_id is null then
    -- نفس السلوك القديم بالحرف: المندوب هو صاحب الجلسة.
    select id
      into v_rep_id
      from sales_reps
     where user_id = auth.uid()
       and company_id = p_company_id
       and is_active = true;

    if v_rep_id is null then
      raise exception 'Not an active rep';
    end if;
  else
    -- إنشاء بالنيابة: للمالك والمدير والأدمن في نفس الشركة.
    select exists (
             select 1
               from company_members cm
              where cm.company_id = p_company_id
                and cm.user_id = auth.uid()
                and cm.role in ('owner', 'admin', 'manager')
                and coalesce(cm.is_active, true)
           )
      into v_can_create;

    -- فحص الدور + الصلاحية: `has_permission` بتحترم denied_permissions،
    -- والمالك بيرجع true تلقائي. الاتنين مع بعض عشان منع صلاحية في
    -- company_members يوقف الإنابة فعلاً.
    if not (coalesce(v_can_create, false)
            and public.has_permission(p_company_id, 'inventory.adjust')) then
      raise exception 'Not allowed to create a stock request for another rep';
    end if;

    select id
      into v_rep_id
      from sales_reps
     where id = p_sales_rep_id
       and company_id = p_company_id
       and is_active = true;

    if v_rep_id is null then
      raise exception 'Rep not found or not active';
    end if;
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'Empty items';
  end if;

  insert into custody_stock_requests (company_id, sales_rep_id, items)
  values (p_company_id, v_rep_id, p_items)
  returning id into v_req_id;

  return jsonb_build_object('request_id', v_req_id, 'status', 'pending');
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.create_warehouse(p_company_id uuid, p_branch_id uuid, p_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_name        text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_branch_name text;
  v_dup         text;
  v_id          uuid;
begin
  if not public.has_permission(p_company_id, 'inventory.adjust') then
    raise exception 'مش مسموح لك تضيف مخزن' using errcode = '42501';
  end if;

  if v_name = '' then
    raise exception 'اسم المخزن مطلوب' using errcode = '22023';
  end if;

  if char_length(v_name) > 60 then
    raise exception 'اسم المخزن أطول من 60 حرف' using errcode = '22023';
  end if;

  select b.name into v_branch_name
  from public.branches b
  where b.id = p_branch_id
    and b.company_id = p_company_id;

  if v_branch_name is null then
    raise exception 'الفرع مش تابع للشركة دي' using errcode = '22023';
  end if;

  select w.name into v_dup
  from public.warehouses w
  where w.company_id = p_company_id
    and w.branch_id = p_branch_id
    and w.kind = 'main'
    and lower(btrim(w.name)) = lower(v_name)
  limit 1;

  if v_dup is not null then
    raise exception 'فيه مخزن في الفرع ده بنفس الاسم: %', v_dup using errcode = '23505';
  end if;

  insert into public.warehouses (company_id, branch_id, name, kind, is_active)
  values (p_company_id, p_branch_id, v_name, 'main', true)
  returning id into v_id;

  return jsonb_build_object(
    'warehouse_id', v_id,
    'name',         v_name,
    'branch_id',    p_branch_id,
    'branch_name',  v_branch_name,
    'kind',         'main'
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.current_sales_rep_id(p_company_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select id from public.sales_reps
  where company_id = p_company_id
    and user_id = auth.uid()
    and is_active = true
  limit 1;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.current_user_company_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
AS $function$
  SELECT company_id FROM public.company_members 
  WHERE user_id = auth.uid() AND is_active = true;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.current_user_is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
AS $function$
  SELECT COALESCE(
    (SELECT is_platform_admin FROM public.profiles WHERE user_id = auth.uid()),
    false
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.current_user_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when coalesce(
                  (select p.is_platform_admin from public.profiles p
                    where p.user_id = auth.uid()),
                  false
                ) then 'admin'
           else 'member'
         end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.custody_transfer_cash(p_company_id uuid, p_rep_id uuid, p_direction text, p_amount numeric, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_treasury uuid;
  v_main_treasury uuid;
  v_from uuid; v_to uuid;
  v_ref uuid := gen_random_uuid();
  v_account_from uuid;
  v_account_to   uuid;
  v_from_bal numeric;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;
  if p_direction not in ('assign','return') then
    raise exception 'Invalid direction: %', p_direction;
  end if;

  select treasury_id into v_rep_treasury
  from sales_reps
  where id = p_rep_id and company_id = p_company_id;
  if v_rep_treasury is null then
    raise exception 'Rep % has no custody treasury', p_rep_id;
  end if;

  v_main_treasury := public._custody_main_treasury(p_company_id);

  if p_direction = 'assign' then
    v_from := v_main_treasury; v_to := v_rep_treasury;
  else
    v_from := v_rep_treasury; v_to := v_main_treasury;
  end if;

  -- ⚠️ NEW: balance check for BOTH directions
  select coalesce(balance,0) into v_from_bal
  from treasury_balances where treasury_id = v_from;

  if v_from_bal < p_amount then
    raise exception 'Insufficient source treasury balance: available % < requested %',
      v_from_bal, p_amount;
  end if;

  -- كل رجل بتاخد حساب خزنتها. قبل كده الاتنين كانوا بياخدوا أول حساب نقدي
  -- في الشركة، فالفلوس كانت بتتحرك في الخزنة وتفضل في حساب الفرع.
  select t.cash_account_id into v_account_from
    from public.treasuries t where t.id = v_from;
  select t.cash_account_id into v_account_to
    from public.treasuries t where t.id = v_to;

  if v_account_from is null or v_account_to is null then
    raise exception 'Treasury % or % has no cash account', v_from, v_to;
  end if;

  -- The drawer legs of a custody transfer are ordinary cash movements: they
  -- need an open shift for whoever records them, and the guard says so. The
  -- refusal is re-worded here so the app shows a message about the transfer.
  begin
  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account_from, v_from, 'out', p_amount,
     'custody_transfer_out', v_ref::text, p_notes, auth.uid(), now());

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account_to, v_to, 'in', p_amount,
     'custody_transfer_in', v_ref::text, p_notes, auth.uid(), now());
  exception when others then
    if sqlerrm in ('shift_required', 'shift_previous_day_open') then
      raise exception using
        errcode = 'P0001',
        message = sqlerrm,
        detail  = 'A custody cash transfer was refused because the person recording it has no open shift for today.',
        hint    = case when sqlerrm = 'shift_required'
                       then 'افتح وردية أولًا، ثم أعد تحويل العهدة.'
                       else 'اقفل وردية اليوم السابق أولًا، ثم أعد تحويل العهدة.'
                  end;
    end if;
    raise;
  end;

  return jsonb_build_object(
    'reference', v_ref,
    'direction', p_direction,
    'from_treasury', v_from,
    'to_treasury', v_to,
    'amount', p_amount
  );
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.custody_transfer_stock(p_company_id uuid, p_rep_id uuid, p_direction text, p_items jsonb, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_wh uuid; v_main_wh uuid; v_from_wh uuid; v_to_wh uuid;
  v_from_branch uuid; v_to_branch uuid; v_from_kind text;
  v_ref uuid := gen_random_uuid(); v_item jsonb;
  v_product_id uuid; v_unit_id uuid; v_quantity numeric; v_available numeric;
  v_processed jsonb := '[]'::jsonb;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;
  if p_direction not in ('assign','return') then raise exception 'Invalid direction: %', p_direction; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'items must be non-empty array'; end if;

  select sr.warehouse_id into v_rep_wh from public.sales_reps sr where sr.id = p_rep_id and sr.company_id = p_company_id;
  if v_rep_wh is null then raise exception 'Rep % has no custody warehouse', p_rep_id; end if;

  -- deterministic choice of the main warehouse (was: limit 1 with no ORDER BY)
  select w.id into v_main_wh
    from public.warehouses w
   where w.company_id = p_company_id and w.kind = 'main'
   order by w.created_at nulls last, w.id
   limit 1;
  if v_main_wh is null then raise exception 'No main warehouse'; end if;

  if p_direction = 'assign' then v_from_wh := v_main_wh; v_to_wh := v_rep_wh;
  else v_from_wh := v_rep_wh; v_to_wh := v_main_wh; end if;

  select w.kind, coalesce(w.branch_id, (select b.id from public.branches b where b.company_id = p_company_id limit 1))
    into v_from_kind, v_from_branch from public.warehouses w where w.id = v_from_wh;

  select coalesce(w.branch_id, (select b.id from public.branches b where b.company_id = p_company_id limit 1))
    into v_to_branch from public.warehouses w where w.id = v_to_wh;

  if v_from_branch is null or v_to_branch is null then raise exception 'Cannot resolve branch'; end if;

  for v_item in select jsonb_array_elements(p_items) loop
    v_product_id := nullif(v_item->>'product_id','')::uuid;
    v_quantity   := nullif(v_item->>'quantity','')::numeric;
    if v_product_id is null or v_quantity is null or v_quantity <= 0 then
      raise exception 'Invalid item: product_id=%, quantity=%', v_product_id, v_quantity; end if;

    select p.default_unit_id into v_unit_id from public.products p where p.id = v_product_id and p.company_id = p_company_id;

    -- availability from the SOURCE WAREHOUSE ledger, for both directions
    select coalesce(quantity_on_hand, 0) into v_available
      from public.warehouse_balances
     where warehouse_id = v_from_wh and product_id = v_product_id;

    if coalesce(v_available, 0) < v_quantity then
      raise exception 'Insufficient stock in warehouse % for product %: available %, requested %',
        v_from_wh, v_product_id, coalesce(v_available, 0), v_quantity;
    end if;

    insert into public.stock_movements (
      company_id, branch_id, product_id, warehouse_id, unit_id,
      movement_type, quantity, unit_cost,
      reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_from_branch, v_product_id, v_from_wh, v_unit_id,
      'custody_out', -v_quantity, null,
      'custody_transfer', v_ref, p_notes, auth.uid()
    );

    insert into public.stock_movements (
      company_id, branch_id, product_id, warehouse_id, unit_id,
      movement_type, quantity, unit_cost,
      reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_to_branch, v_product_id, v_to_wh, v_unit_id,
      'custody_in', v_quantity, null,
      'custody_transfer', v_ref, p_notes, auth.uid()
    );

    v_processed := v_processed || jsonb_build_object('product_id', v_product_id, 'quantity', v_quantity);
  end loop;

  return jsonb_build_object(
    'reference', v_ref, 'direction', p_direction,
    'from_warehouse', v_from_wh, 'to_warehouse', v_to_wh,
    'items_count', jsonb_array_length(v_processed), 'items', v_processed
  );
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.customer_balance_expected(p_customer_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with v as (
    select c.company_id
      from public.customers c
     where c.id = p_customer_id
  )
  select coalesce((select sum(s.total - s.paid_amount)
                     from public.sales s
                    where s.customer_id = p_customer_id
                      and s.company_id = (select company_id from v)
                      and s.status = 'confirmed'), 0)
       - coalesce((select sum(r.credit_amount)
                     from public.sale_returns r
                    where r.customer_id = p_customer_id
                      and r.company_id = (select company_id from v)
                      and r.status = 'confirmed'), 0)
       - coalesce((select sum(cp.amount)
                     from public.customer_payments cp
                    where cp.customer_id = p_customer_id
                      and cp.company_id = (select company_id from v)), 0)
       + coalesce((select sum(a.amount)
                     from public.customer_balance_adjustments a
                    where a.customer_id = p_customer_id
                      and a.company_id = (select company_id from v)), 0);
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.dashboard_totals(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
with tz as (
  select coalesce(c.timezone, 'Africa/Cairo') as name
    from public.companies c
   where c.id = p_company_id
),
bounds as (
  select (date_trunc('day', now() at time zone tz.name) at time zone tz.name) as today_start,
         (date_trunc('month', now() at time zone tz.name) at time zone tz.name) as month_start,
         case when p_from is null or p_to is null then null
              else p_from - (p_to - p_from) end as prev_from,
         p_from as prev_to
    from tz
),
confirmed_sales as (
  select s.id, s.total, s.paid_amount, s.sale_date,
         greatest(s.total - s.paid_amount, 0) as due
    from public.sales s
   where s.company_id = p_company_id
     and s.status = 'confirmed'
     and (p_branch_id is null or s.branch_id = p_branch_id)
),
cur as (
  select * from confirmed_sales
   where (p_from is null or sale_date >= p_from)
     and (p_to is null or sale_date <= p_to)
),
prev as (
  select cs.* from confirmed_sales cs, bounds b
   where b.prev_from is not null
     and cs.sale_date >= b.prev_from
     and cs.sale_date < b.prev_to
),
tday as (
  select cs.* from confirmed_sales cs, bounds b
   where cs.sale_date >= b.today_start
),
mth as (
  select cs.* from confirmed_sales cs, bounds b
   where cs.sale_date >= b.month_start
),
-- Cancelled invoices of the current month. Counted from `sales` directly:
-- `confirmed_sales` is already filtered to status = 'confirmed'.
mth_cancelled as (
  select count(*) as n
    from public.sales s, bounds b
   where s.company_id = p_company_id
     and (p_branch_id is null or s.branch_id = p_branch_id)
     and s.status = 'cancelled'
     and s.sale_date >= b.month_start
),
pay as (
  select sp.payment_method as method, sum(sp.amount) as amount
    from public.sale_payments sp
    join cur on cur.id = sp.sale_id
   group by sp.payment_method
),
prod as (
  select si.product_id, sum(si.quantity) as quantity, sum(si.line_total) as revenue
    from public.sale_items si
    join cur on cur.id = si.sale_id
   group by si.product_id
),
top_products as (
  select p.product_id, pr.name, p.quantity, p.revenue
    from prod p
    left join public.products pr on pr.id = p.product_id
   order by p.revenue desc
   limit 5
),
days as (
  select gs::date as day_local
    from tz, generate_series(
           (date_trunc('day', now() at time zone tz.name) - interval '6 days'),
           date_trunc('day', now() at time zone tz.name),
           interval '1 day') gs
),
daily as (
  select d.day_local,
         coalesce(sum(cs.total), 0) as sales_total,
         count(cs.id) as invoices
    from days d
   cross join tz
    left join confirmed_sales cs
      on (cs.sale_date at time zone tz.name)::date = d.day_local
   group by d.day_local
)
select jsonb_build_object(
  'period', jsonb_build_object(
    'invoices',    (select count(*) from cur),
    'sales_total', coalesce((select sum(total) from cur), 0),
    'paid_total',  coalesce((select sum(paid_amount) from cur), 0),
    'due_total',   coalesce((select sum(due) from cur), 0)
  ),
  'previous', jsonb_build_object(
    'invoices',    (select count(*) from prev),
    'sales_total', coalesce((select sum(total) from prev), 0),
    'paid_total',  coalesce((select sum(paid_amount) from prev), 0),
    'due_total',   coalesce((select sum(due) from prev), 0)
  ),
  'today', jsonb_build_object(
    'invoices',    (select count(*) from tday),
    'sales_total', coalesce((select sum(total) from tday), 0),
    'paid_total',  coalesce((select sum(paid_amount) from tday), 0),
    'due_total',   coalesce((select sum(due) from tday), 0)
  ),
  'month', jsonb_build_object(
    'invoices',    (select count(*) from mth),
    'sales_total', coalesce((select sum(total) from mth), 0),
    'paid_total',  coalesce((select sum(paid_amount) from mth), 0),
    'due_total',   coalesce((select sum(due) from mth), 0),
    'cancelled',   (select n from mth_cancelled)
  ),
  'payments', coalesce((
    select jsonb_agg(jsonb_build_object('method', method, 'amount', amount) order by amount desc)
      from pay), '[]'::jsonb),
  'top_products', coalesce((
    select jsonb_agg(jsonb_build_object(
             'product_id', product_id,
             'name', coalesce(name, 'صنف محذوف'),
             'quantity', quantity,
             'revenue', revenue) order by revenue desc)
      from top_products), '[]'::jsonb),
  'daily', coalesce((
    select jsonb_agg(jsonb_build_object(
             'day', day_local,
             'sales_total', sales_total,
             'invoices', invoices) order by day_local)
      from daily), '[]'::jsonb)
)
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.delete_tenant(p_tenant_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
    delete from public.tenants where id = p_tenant_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.employee_advances_totals(p_company_id uuid)
 RETURNS TABLE(advances_count bigint, open_count bigint, open_remaining numeric, total_paid numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      count(*)::bigint,
      count(*) filter (where a.remaining_amount > 0)::bigint,
      coalesce(sum(a.remaining_amount) filter (where a.remaining_amount > 0), 0),
      coalesce(sum(a.amount), 0)
    from public.employee_advances a
    where a.company_id = p_company_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.ensure_cash_accounts(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_types text[] := array['cash', 'card', 'bank'];
  v_labels text[] := array['الخزنة النقدية', 'حساب البطاقة', 'حساب البنك'];
  v_type text;
  v_label text;
  v_account_id uuid;
  v_created int := 0;
  v_gl_code text;
  v_gl_account_id uuid;
begin
  for i in 1 .. array_length(v_types, 1) loop
    v_type := v_types[i];
    v_label := v_labels[i];

    select id into v_account_id
      from public.cash_accounts
     where company_id = p_company_id
       and type = v_type
       and is_active = true
     order by created_at
     limit 1;

    if v_account_id is not null then
      continue;
    end if;

    insert into public.cash_accounts (company_id, name, type, is_active)
    values (p_company_id, v_label, v_type, true)
    returning id into v_account_id;

    v_created := v_created + 1;

    v_gl_code := public.gl_code_for_cash_type(v_type);
    select id into v_gl_account_id
      from public.gl_accounts
     where company_id = p_company_id
       and code = v_gl_code
     limit 1;

    if v_gl_account_id is not null then
      update public.gl_accounts
         set cash_account_id = v_account_id
       where id = v_gl_account_id
         and cash_account_id is null;
    end if;
  end loop;

  return v_created;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.ensure_main_treasury(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_account uuid;
begin
  select id into v_id
    from public.treasuries
   where company_id = p_company_id
     and kind = 'main'
   order by created_at
   limit 1;

  if v_id is not null then
    return v_id;
  end if;

  perform public.ensure_cash_accounts(p_company_id);

  select id into v_account
    from public.cash_accounts
   where company_id = p_company_id
     and type = 'cash'
     and is_active = true
   order by created_at
   limit 1;

  if v_account is null then
    return null;
  end if;

  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, is_active)
  values (p_company_id, null, 'الخزنة الرئيسية', 'main', v_account, true)
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.expenses_totals(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date, p_search text DEFAULT NULL::text)
 RETURNS TABLE(expenses_count bigint, expenses_total numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_search text := nullif(btrim(coalesce(p_search, '')), '');
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      count(*)::bigint,
      coalesce(sum(e.amount), 0)::numeric
    from public.expenses e
    left join public.cash_categories c on c.id = e.category_id
    where e.company_id = p_company_id
      and (p_branch_id is null or e.branch_id = p_branch_id)
      and (p_from is null or e.expense_date >= p_from)
      and (p_to is null or e.expense_date <= p_to)
      and (
        v_search is null
        or position(v_search in lower(e.description)) > 0
        or position(v_search in lower(coalesce(c.name, ''))) > 0
        or position(v_search in lower(coalesce(e.reference, ''))) > 0
      );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.fill_item_product_name()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_name text;
begin
  if nullif(btrim(coalesce(new.product_name, '')), '') is not null then
    return new;
  end if;

  if new.product_id is null then
    return new;
  end if;

  select p.name into v_name
    from public.products p
   where p.id = new.product_id;

  if v_name is not null then
    new.product_name := v_name;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.generate_company_alerts(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_created   integer := 0;
  v_id        uuid;
  v_key       text;
  v_today     text := to_char(current_date, 'YYYY-MM-DD');
  v_count     integer := 0;
  v_amount    numeric(15,4) := 0;
  v_name      text;
  v_until     timestamptz;
  v_lifetime  boolean := false;
  r           record;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  if not public.is_company_member(p_company_id) then
    raise exception 'Only a company member can refresh its notifications'
      using errcode = '42501';
  end if;

  -- (a) منتجات وصلت للحد الأدنى — لكل مخزن لوحده.
  for r in
    select p.id,
           p.name,
           p.min_stock,
           w.id   as warehouse_id,
           w.name as warehouse_name,
           coalesce(ws.quantity_on_hand, 0) as qty
      from public.warehouses w
      join public.products p
        on p.company_id = w.company_id
       and p.is_active = true
       and coalesce(p.min_stock, 0) > 0
      left join public.warehouse_balances ws
        on ws.warehouse_id = w.id
       and ws.product_id = p.id
     where w.company_id = p_company_id
       and w.kind = 'main'
       and w.is_active is not false
       and coalesce(ws.quantity_on_hand, 0) <= p.min_stock
     order by coalesce(ws.quantity_on_hand, 0) asc
     limit 100
  loop
    if r.qty <= 0 then
      v_key := 'out_of_stock:' || r.id::text || ':' || r.warehouse_id::text || ':' || v_today;
      v_id := public.notify_company(
        p_company_id, 'out_of_stock', 'critical',
        'نفد من المخزون: ' || r.name || ' — ' || r.warehouse_name,
        'الرصيد صفر في «' || r.warehouse_name || '» — الحد الأدنى ' ||
          to_char(r.min_stock, 'FM999,999,990.####'),
        'inventory', r.id, v_key
      );
    else
      v_key := 'low_stock:' || r.id::text || ':' || r.warehouse_id::text || ':' || v_today;
      v_id := public.notify_company(
        p_company_id, 'low_stock', 'warning',
        'مخزون منخفض: ' || r.name || ' — ' || r.warehouse_name,
        'المتبقي ' || to_char(r.qty, 'FM999,999,990.####') || ' في «' || r.warehouse_name ||
          '» — الحد الأدنى ' || to_char(r.min_stock, 'FM999,999,990.####'),
        'inventory', r.id, v_key
      );
    end if;

    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end loop;

  -- (b) Confirmed invoices still unpaid after 30 days.
  select count(*), coalesce(sum(s.total - s.paid_amount), 0)
    into v_count, v_amount
    from public.sales s
   where s.company_id = p_company_id
     and s.status = 'confirmed'
     and s.payment_status <> 'paid'
     and s.total > s.paid_amount
     and s.sale_date < now() - interval '30 days';

  if v_count > 0 then
    v_key := 'unpaid_sales:' || v_today;
    v_id := public.notify_company(
      p_company_id,
      'unpaid_sales',
      'warning',
      'فواتير آجلة متأخرة',
      v_count::text || ' فاتورة بإجمالي ' ||
        to_char(v_amount, 'FM999,999,990.00') ||
        ' ج.م متأخرة أكثر من 30 يوم.',
      'sales',
      null,
      v_key
    );
    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end if;

  -- (c) Subscription ending within a week (a lifetime licence never expires).
  select c.name, c.subscribed_until, coalesce(c.is_lifetime, false)
    into v_name, v_until, v_lifetime
    from public.companies c
   where c.id = p_company_id;

  if not v_lifetime
     and v_until is not null
     and v_until <= now() + interval '7 days' then
    v_key := 'subscription_expiring:' || to_char(v_until, 'YYYY-MM-DD');
    v_id := public.notify_company(
      p_company_id,
      'subscription_expiring',
      'critical',
      'الاشتراك ينتهي قريباً',
      'ينتهي اشتراك ' || coalesce(v_name, 'الشركة') || ' في ' ||
        to_char(v_until at time zone 'Africa/Cairo', 'YYYY-MM-DD') || '.',
      'subscription',
      null,
      v_key
    );
    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end if;

  return v_created;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_admin_users()
 RETURNS TABLE(user_id uuid, full_name text, email text, is_platform_admin boolean, is_platform_staff boolean, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_platform_admin() then
    raise exception 'Access denied: platform admin only';
  end if;

  return query
  select 
    p.user_id, 
    p.full_name, 
    u.email::text, 
    p.is_platform_admin, 
    p.is_platform_staff,
    p.created_at
  from public.profiles p
  join auth.users u on u.id = p.user_id
  order by p.created_at desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_all_tenants_data()
 RETURNS TABLE(id uuid, name text, email text, plan text, expires_at date, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
    return query
    select t.id, t.name, p.email, t.plan, t.expires_at, t.created_at
    from public.tenants t
    left join public.profiles p on p.tenant_id = t.id and p.role = 'admin'
    order by t.created_at desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_audit_logs(p_action_prefix text DEFAULT NULL::text, p_entity_type text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, created_at timestamp with time zone, actor_user_id uuid, actor_email text, action text, entity_type text, entity_id uuid, entity_label text, reason text, before_state jsonb, after_state jsonb, metadata jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT al.id, al.created_at, al.actor_user_id, al.actor_email,
         al.action, al.entity_type, al.entity_id, al.entity_label,
         al.reason, al.before_state, al.after_state, al.metadata
    FROM public.audit_logs al
   WHERE (p_action_prefix IS NULL
          OR al.action LIKE p_action_prefix || '%')
     AND (p_entity_type IS NULL
          OR al.entity_type = p_entity_type)
     AND (p_search IS NULL OR length(trim(p_search)) = 0
          OR al.entity_label ILIKE '%' || p_search || '%'
          OR al.actor_email  ILIKE '%' || p_search || '%'
          OR al.reason       ILIKE '%' || p_search || '%')
   ORDER BY al.created_at DESC
   LIMIT  GREATEST(1, LEAST(COALESCE(p_limit, 100), 500))
   OFFSET GREATEST(0, COALESCE(p_offset, 0));
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_customer_invoices(p_company_id uuid, p_customer_id uuid, p_limit integer DEFAULT 20)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, paid_at_sale numeric, payment_status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.paid_amount as paid_at_sale, s.payment_status
    from public.sales s
    where s.company_id   = p_company_id
      and s.customer_id  = p_customer_id
      and s.status       = 'confirmed'
    order by s.sale_date desc
    limit coalesce(p_limit, 20);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_customer_statement(p_company_id uuid, p_customer_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(entry_type text, entry_id uuid, entry_date timestamp with time zone, ref_number text, method text, amount numeric, paid_amount numeric, remaining numeric, notes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_tz      text;
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  -- حدود بتوقيت الشركة: `sale_date::date` كان بيستخدم توقيت الجلسة (UTC)،
  -- فكان بيحسب فواتير 00:00–02:00 القاهرة على اليوم اللي قبله.
  v_from_ts := case when p_from_date is null then null
                    else (p_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when p_to_date is null then null
                    else ((p_to_date + 1)::timestamp at time zone v_tz) end;

  return query
    select
      'sale'::text as entry_type, s.id as entry_id,
      s.sale_date::timestamptz as entry_date,
      s.invoice_number as ref_number, null::text as method,
      s.total as amount, s.paid_amount as paid_amount,
      (s.total - s.paid_amount) as remaining, s.notes as notes
    from public.sales s
    where s.company_id  = p_company_id
      and s.customer_id = p_customer_id
      and s.status      = 'confirmed'
      and (v_from_ts is null or s.sale_date >= v_from_ts)
      and (v_to_ts   is null or s.sale_date <  v_to_ts)

    union all

    select
      'payment'::text as entry_type, cp.id as entry_id,
      cp.created_at as entry_date, null::text as ref_number,
      cp.method as method, cp.amount as amount,
      null::numeric as paid_amount, null::numeric as remaining,
      cp.notes as notes
    from public.customer_payments cp
    where cp.company_id  = p_company_id
      and cp.customer_id = p_customer_id
      and (v_from_ts is null or cp.created_at >= v_from_ts)
      and (v_to_ts   is null or cp.created_at <  v_to_ts)

    order by entry_date asc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_customer_unpaid_invoices(p_company_id uuid, p_customer_id uuid)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, paid_amount numeric, remaining numeric, payment_status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.paid_amount,
      (s.total - s.paid_amount) as remaining,
      s.payment_status
    from public.sales s
    where s.company_id    = p_company_id
      and s.customer_id   = p_customer_id
      and s.status        = 'confirmed'
      and s.paid_amount   < s.total
    order by s.sale_date asc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_database_usage()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
  v_total_size text;
  v_total_bytes bigint;
  -- افتراضي: حد الخطة المجانية 500 ميجا. يمكنك تعديل هذا الرقم إذا رقيت لخطة Pro (8 جيجا = 8192)
  v_limit_mb int := 500; 
  v_limit_bytes bigint;
  v_usage_percent numeric;
BEGIN
  -- التحقق من صلاحية الأدمن
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE user_id = auth.uid() AND is_platform_admin = true) THEN
    RAISE EXCEPTION 'Access denied. Platform admin only.';
  END IF;

  -- جلب حجم قاعدة البيانات
  SELECT pg_size_pretty(pg_database_size(current_database())) INTO v_total_size;
  SELECT pg_database_size(current_database()) INTO v_total_bytes;
  
  v_limit_bytes := v_limit_mb * 1024 * 1024;
  v_usage_percent := (v_total_bytes::numeric / v_limit_bytes) * 100;

  RETURN json_build_object(
    'db_size_pretty', v_total_size,
    'db_size_bytes', v_total_bytes,
    'limit_mb', v_limit_mb,
    'usage_percent', round(v_usage_percent, 2)
  );
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_main_warehouse_stock_for_rep(p_company_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, barcode text, unit_id uuid, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_main_wh uuid; v_branch_id uuid;
begin
  if not exists (select 1 from sales_reps where user_id = auth.uid() and company_id = p_company_id and is_active = true) then raise exception 'Permission denied'; end if;

  select w.id, w.branch_id into v_main_wh, v_branch_id
    from warehouses w
   where w.company_id = p_company_id
     and w.kind = 'main'
     and w.is_active is not false
     and w.branch_id = (
       select sr.branch_id from sales_reps sr
        where sr.user_id = auth.uid() and sr.company_id = p_company_id and sr.is_active = true
        limit 1)
   order by w.is_default desc, w.created_at nulls last, w.id
   limit 1;

  if v_main_wh is null then
    select w.id, w.branch_id into v_main_wh, v_branch_id
      from warehouses w
     where w.company_id = p_company_id and w.kind = 'main' and w.is_active is not false
     order by w.is_default desc, w.created_at nulls last, w.id
     limit 1;
  end if;

  if v_main_wh is null then return; end if;

  -- رصيد المخزن الرئيسي نفسه، مش رصيد الفرع.
  return query
    select p.id, p.name, p.sku, nullif(btrim(coalesce(p.barcode, '')), ''),
           p.default_unit_id, u.name, wb.quantity_on_hand
    from public.warehouse_balances wb
    join products p on p.id = wb.product_id and p.company_id = p_company_id
    left join units u on u.id = p.default_unit_id
    where wb.warehouse_id = v_main_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_my_companies()
 RETURNS SETOF companies
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.*
    from public.companies c
    join public.company_members m
      on m.company_id = c.id
   where m.user_id = auth.uid()
     and m.is_active
   order by c.name;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_my_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
    SELECT role FROM public.profiles WHERE id = auth.uid();
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_my_tenant()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.get_my_tenant_id();
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_my_tenant_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select nullif(
    current_setting('request.jwt.claims', true)::jsonb
      -> 'app_metadata' ->> 'tenant_id',
    ''
  )::uuid;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_platform_overview()
 RETURNS TABLE(companies_total integer, companies_active integer, companies_trial integer, companies_suspended integer, companies_lifetime integer, companies_new_today integer, companies_new_this_month integer, companies_new_this_year integer, companies_active_last_7d integer, users_total integer, branches_total integer, sales_total bigint, sales_today bigint, sales_this_month bigint, products_total bigint, customers_total bigint, revenue_total numeric, revenue_this_month numeric, computed_at timestamp with time zone, recent_companies jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_now          timestamptz := now();
  v_today_start  timestamptz :=
    date_trunc('day',   v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_month_start  timestamptz :=
    date_trunc('month', v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_year_start   timestamptz :=
    date_trunc('year',  v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_7d_ago       timestamptz := v_now - interval '7 days';
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    (SELECT COUNT(*)::int FROM public.companies),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE subscription_status = 'active'
        AND NOT is_suspended AND NOT is_lifetime),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE subscription_status = 'trial' AND NOT is_suspended),
    (SELECT COUNT(*)::int FROM public.companies WHERE is_suspended = true),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE is_lifetime = true AND NOT is_suspended),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_today_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_month_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_year_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE updated_at >= v_7d_ago),
    (SELECT COUNT(*)::int FROM public.profiles),
    (SELECT COUNT(*)::int FROM public.branches),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided'),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided' AND sale_date >= v_today_start),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided' AND sale_date >= v_month_start),
    (SELECT COUNT(*)::bigint FROM public.products),
    (SELECT COUNT(*)::bigint FROM public.customers),
    (SELECT COALESCE(SUM(amount), 0)::numeric FROM public.subscription_payments),
    (SELECT COALESCE(SUM(amount), 0)::numeric FROM public.subscription_payments
      WHERE created_at >= v_month_start),
    v_now,
    (SELECT COALESCE(
              jsonb_agg(to_jsonb(t) ORDER BY t.created_at DESC),
              '[]'::jsonb)
       FROM (
         SELECT id, name, subscription_status, is_suspended, is_lifetime, created_at
           FROM public.companies
          ORDER BY created_at DESC
          LIMIT 5
       ) AS t
    );
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_platform_team()
 RETURNS TABLE(user_id uuid, full_name text, email text, is_platform_admin boolean, is_platform_staff boolean, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_platform_admin() then
    raise exception 'Access denied: platform admin only';
  end if;

  return query
  select 
    p.user_id, 
    p.full_name, 
    u.email::text, 
    p.is_platform_admin, 
    p.is_platform_staff,
    p.created_at
  from public.profiles p
  join auth.users u on u.id = p.user_id
  where p.is_platform_admin = true OR p.is_platform_staff = true -- ✅ الفلتر هنا فقط
  order by p.created_at desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_pos_catalogue(p_company_id uuid, p_branch_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, default_unit_id uuid, default_unit_name text, default_price numeric, min_price numeric, max_price numeric, barcode text, sku text, stock_qty numeric, extra_units jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      p.id, p.name, p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price, p.max_selling_price,
      p.barcode, p.sku,
      coalesce((
        select ib.quantity_on_hand from inventory_balances ib
        where ib.product_id = p.id and ib.branch_id = p_branch_id limit 1
      ), 0),
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id, 'unit_id', pu.unit_id, 'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from product_units pu
        join units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb)
    from products p
    left join units du on du.id = p.default_unit_id
    where p.company_id = p_company_id and p.is_active = true
    order by p.name;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_pos_catalogue_warehouse(p_company_id uuid, p_branch_id uuid, p_warehouse_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, default_unit_id uuid, default_unit_name text, default_price numeric, min_price numeric, max_price numeric, barcode text, sku text, stock_qty numeric, extra_units jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      p.id, p.name, p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price, p.max_selling_price,
      p.barcode, p.sku,
      coalesce((
        select ws.quantity_on_hand
        from public.warehouse_balances ws
        where ws.product_id = p.id and ws.warehouse_id = p_warehouse_id
        limit 1
      ), 0),
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id, 'unit_id', pu.unit_id, 'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from product_units pu
        join units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb)
    from products p
    left join units du on du.id = p.default_unit_id
    where p.company_id = p_company_id and p.is_active = true
    order by p.name;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_pos_customers(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, phone text, balance numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select c.id, c.name, c.phone, coalesce(c.balance, 0)
    from customers c
    where c.company_id = p_company_id and c.is_active = true
    order by c.name;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_collections(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, amount numeric, method text, reference text, notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_tz      text;
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_ts := case when p_from_date is null then null
                    else (p_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when p_to_date is null then null
                    else ((p_to_date + 1)::timestamp at time zone v_tz) end;

  return query
    select
      cp.id, cp.customer_id, c.name as customer_name,
      cp.amount, cp.method, cp.reference, cp.notes, cp.created_at
    from public.customer_payments cp
    left join public.customers c
      on c.id = cp.customer_id and c.company_id = cp.company_id
    where cp.company_id    = p_company_id
      and cp.sales_rep_id  = p_sales_rep_id
      and (v_from_ts is null or cp.created_at >= v_from_ts)
      and (v_to_ts   is null or cp.created_at <  v_to_ts)
    order by cp.created_at desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_custody_dashboard(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_id uuid;
begin
  select id into v_rep_id
  from sales_reps
  where user_id = auth.uid()
    and company_id = p_company_id
    and is_active = true;
  if v_rep_id is null then
    raise exception 'Not an active rep in this company';
  end if;

  return (
    select to_jsonb(s)
    from rep_custody_summary s
    where s.sales_rep_id = v_rep_id
  );
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_custody_ledger_cash(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(id uuid, transaction_date timestamp with time zone, direction text, amount numeric, source_type text, reference text, notes text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_t uuid;
begin
  -- إصلاح: استخدام sr.id
  select sr.treasury_id into v_t from sales_reps sr
  where sr.user_id = auth.uid() and sr.company_id = p_company_id and sr.is_active = true;
  
  if v_t is null then raise exception 'No active custody treasury'; end if;
  
  return query select ct.id, ct.transaction_date, ct.direction, ct.amount,
    ct.source_type, ct.reference, ct.notes
    from cash_transactions ct
    where ct.treasury_id = v_t
      and (p_from is null or ct.transaction_date >= p_from)
      and (p_to is null or ct.transaction_date <= p_to)
    order by ct.transaction_date desc;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_dashboard(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  return (
    with
      v_today as (select date_trunc('day',   now()) as ts),
      v_month as (select date_trunc('month', now()) as ts)
    select jsonb_build_object(
      'today_sales', coalesce((
        select sum(total) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_today)
      ), 0),
      'today_invoices', coalesce((
        select count(*) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_today)
      ), 0),
      'today_collections', coalesce((
        select sum(amount) from public.customer_payments
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and created_at  >= (select ts from v_today)
      ), 0),
      'month_sales', coalesce((
        select sum(total) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_month)
      ), 0),
      'customers_count', coalesce((
        select count(*) from public.customers
        where company_id = p_company_id
      ), 0),
      'monthly_target', coalesce((
        select r.target
        from public.sales_reps sr
        join public.reps r on r.id = sr.rep_id
        where sr.id = p_sales_rep_id
        limit 1
      ), 0),
      'recent_sales', coalesce((
        select jsonb_agg(row_to_json(x)) from (
          select invoice_number as title, total as amount, sale_date as date
          from public.sales
          where company_id   = p_company_id
            and sales_rep_id = p_sales_rep_id
            and status      <> 'cancelled'
          order by sale_date desc limit 3
        ) x
      ), '[]'::jsonb),
      'recent_payments', coalesce((
        select jsonb_agg(row_to_json(x)) from (
          select amount, created_at as date
          from public.customer_payments
          where company_id   = p_company_id
            and sales_rep_id = p_sales_rep_id
          order by created_at desc limit 3
        ) x
      ), '[]'::jsonb)
    )
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_own_stock(p_company_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_wh uuid;
begin
  select warehouse_id into v_wh
  from public.sales_reps
  where user_id = auth.uid()
    and company_id = p_company_id
    and is_active = true;

  if v_wh is null then
    return;
  end if;

  return query
    select p.id, p.name, p.sku,
           u.name,
           wb.quantity_on_hand
    from public.warehouse_balances wb
    join public.products p
      on p.id = wb.product_id and p.company_id = p_company_id
    left join public.units u on u.id = p.default_unit_id
    where wb.warehouse_id = v_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_pos_catalogue(p_company_id uuid, p_branch_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, default_unit_id uuid, default_unit_name text, default_price numeric, min_price numeric, max_price numeric, barcode text, sku text, stock_qty numeric, extra_units jsonb, catalogue_source text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rep uuid;
  v_wh  uuid;
  v_kind text;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select sr.id, sr.warehouse_id
    into v_rep, v_wh
    from public.sales_reps sr
   where sr.id = public.current_sales_rep_id(p_company_id);

  -- نفس قاعدة stock_movements_fill_warehouse: لو sales_reps.warehouse_id
  -- فاضي، مخزن العهدة هو اللي مربوط بالمندوب في warehouses.
  if v_rep is not null and v_wh is null then
    select w.id into v_wh
      from public.warehouses w
     where w.company_id = p_company_id
       and w.sales_rep_id = v_rep
       and w.kind = 'rep_custody'
       and w.is_active is not false
     order by w.id
     limit 1;
  end if;

  -- ونفس قاعدة apply_stock_movement: الحركة بتتعامل معاملة العهدة بس لو
  -- المخزن نفسه kind = 'rep_custody'. أي مخزن تاني = مخزون الفرع.
  if v_wh is not null then
    select w.kind into v_kind from public.warehouses w where w.id = v_wh;
  end if;

  -- مندوب بلا عهدة (أو مستخدم مش مندوب): كتالوج مخزن الفرع، بمصدر واضح.
  if v_wh is null or v_kind is distinct from 'rep_custody' then
    return query
      select c.product_id, c.product_name, c.default_unit_id, c.default_unit_name,
             c.default_price, c.min_price, c.max_price, c.barcode, c.sku,
             c.stock_qty, c.extra_units, 'branch'::text
        from public.get_pos_catalogue(p_company_id, p_branch_id) as c;
    return;
  end if;

  return query
    select
      p.id,
      p.name,
      p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price,
      p.max_selling_price,
      p.barcode,
      p.sku,
      wb.quantity_on_hand,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id,
          'unit_id', pu.unit_id,
          'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from public.product_units pu
        join public.units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb),
      'custody'::text
    from public.warehouse_balances wb
    join public.products p
      on p.id = wb.product_id
     and p.company_id = p_company_id
     and p.is_active = true
    left join public.units du on du.id = p.default_unit_id
    where wb.warehouse_id = v_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_reports(p_company_id uuid, p_sales_rep_id uuid, p_from_date date, p_to_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_tz      text;
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_ts := case when p_from_date is null then null
                    else (p_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when p_to_date is null then null
                    else ((p_to_date + 1)::timestamp at time zone v_tz) end;

  return (
    with
      v_sales as (
        select s.id, s.total, s.sale_date, s.customer_id
        from public.sales s
        where s.company_id   = p_company_id
          and s.sales_rep_id = p_sales_rep_id
          and s.status      <> 'cancelled'
          and s.sale_date   >= v_from_ts
          and s.sale_date   <  v_to_ts
      ),
      v_payments as (
        select cp.id, cp.amount, cp.method, cp.created_at, cp.customer_id
        from public.customer_payments cp
        where cp.company_id   = p_company_id
          and cp.sales_rep_id = p_sales_rep_id
          and cp.created_at   >= v_from_ts
          and cp.created_at   <  v_to_ts
      ),
      v_returns as (
        select sr.id, sr.total
        from public.sale_returns sr
        where sr.company_id   = p_company_id
          and sr.sales_rep_id = p_sales_rep_id
          and sr.status       = 'confirmed'
          and sr.return_date  between p_from_date and p_to_date
      )
    select jsonb_build_object(
      'sales_total',       coalesce((select sum(total)   from v_sales), 0),
      'sales_count',       coalesce((select count(*)     from v_sales), 0),
      'collections_total', coalesce((select sum(amount)  from v_payments), 0),
      'collections_count', coalesce((select count(*)     from v_payments), 0),
      'returns_total',     coalesce((select sum(total)   from v_returns), 0),
      'returns_count',     coalesce((select count(*)     from v_returns), 0),
      'net_total',
        coalesce((select sum(total)  from v_sales), 0)
        - coalesce((select sum(total) from v_returns), 0),
      'daily_sales', coalesce((
        select jsonb_agg(row_to_json(d) order by d.day) from (
          select (sale_date at time zone v_tz)::date as day,
                 sum(total) as total, count(*) as invoices
          from v_sales group by (sale_date at time zone v_tz)::date
        ) d
      ), '[]'::jsonb),
      'by_method', coalesce((
        select jsonb_agg(row_to_json(m) order by m.total desc) from (
          select method, sum(amount) as total, count(*) as count
          from v_payments group by method
        ) m
      ), '[]'::jsonb),
      'top_products', coalesce((
        select jsonb_agg(row_to_json(p) order by p.total desc) from (
          select si.product_id, pr.name as product_name,
                 sum(si.quantity) as qty, sum(si.line_total) as total
          from public.sale_items si
          join v_sales v on v.id = si.sale_id
          join public.products pr on pr.id = si.product_id
          group by si.product_id, pr.name limit 5
        ) p
      ), '[]'::jsonb),
      'top_customers', coalesce((
        select jsonb_agg(row_to_json(c) order by c.total desc) from (
          select s.customer_id, cu.name as customer_name,
                 sum(s.total) as total, count(*) as invoices
          from v_sales s
          join public.customers cu on cu.id = s.customer_id
          where s.customer_id is not null
          group by s.customer_id, cu.name limit 5
        ) c
      ), '[]'::jsonb),
      'debts_total', coalesce((
        select sum(balance) from public.customers
        where company_id = p_company_id and is_active = true and balance > 0
      ), 0),
      'debts', coalesce((
        select jsonb_agg(row_to_json(dd) order by dd.balance desc) from (
          select c.id as customer_id, c.name as customer_name, c.balance, c.phone
          from public.customers c
          where c.company_id = p_company_id and c.is_active = true and c.balance > 0
          order by c.balance desc limit 20
        ) dd
      ), '[]'::jsonb)
    )
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_returns(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, return_number text, return_date timestamp with time zone, total numeric, status text, refund_method text, customer_id uuid, customer_name text, sale_id uuid, invoice_number text, notes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  return query
    select
      sr.id, sr.return_number, sr.return_date::timestamptz, sr.total,
      sr.status, sr.refund_method, sr.customer_id,
      c.name as customer_name, sr.sale_id, s.invoice_number, sr.notes
    from public.sale_returns sr
    left join public.customers c
      on c.id = sr.customer_id and c.company_id = sr.company_id
    left join public.sales s
      on s.id = sr.sale_id and s.company_id = sr.company_id
    where sr.company_id    = p_company_id
      and sr.sales_rep_id  = p_sales_rep_id
      and (p_from_date is null or sr.return_date >= p_from_date)
      and (p_to_date   is null or sr.return_date <= p_to_date)
    order by sr.return_date desc, sr.created_at desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_sale_detail(p_sale_id uuid, p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
  v_rep_id uuid;
begin
  -- الأول: الفاتورة دي في الشركة دي؟ لو لأ، بنرجّع null زي ما كانت بتعمل
  -- بالظبط (مفيش تسريب ومفيش تغيير في السلوك).
  select s.sales_rep_id
    into v_rep_id
    from public.sales s
   where s.id = p_sale_id
     and s.company_id = p_company_id;
  if not found then
    return null;
  end if;

  -- وبعدين: صاحب الفاتورة أو owner/admin/manager. فاتورة من غير مندوب
  -- (بيعة من الإدارة) مالهاش صاحب، فبتتقفل على الإدارة.
  if not (public.has_company_role(p_company_id,
                                  array['owner','admin','manager'])
          or coalesce(public.current_sales_rep_id(p_company_id) = v_rep_id,
                      false)) then
    raise exception 'الوصول لتفاصيل الفاتورة دي مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

  select jsonb_build_object(
    'id', s.id,
    'invoice_number', s.invoice_number,
    'customer_id', s.customer_id,
    'customer_name', coalesce(c.name, 'عميل نقدي'),
    'customer_phone', c.phone,
    'sale_date', s.sale_date,
    'status', s.status,
    'payment_status', s.payment_status,
    'subtotal', s.subtotal,
    'discount', s.discount,
    'tax_amount', s.tax_amount,
    'total', s.total,
    'paid_amount', s.paid_amount,
    'previous_balance', s.previous_balance,
    'total_required', s.total_required,
    'paid_at_sale', s.paid_at_sale,
    'new_balance', s.new_balance,
    'balance_snapshot_at', s.balance_snapshot_at,
    'notes', s.notes,
    'confirmed_at', s.confirmed_at,
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', si.id,
        'product_id', si.product_id,
        'product_name', coalesce(p.name, 'منتج محذوف'),
        'unit_id', si.unit_id,
        'unit_name', coalesce(u.name, 'قطعة'),
        'quantity', si.quantity,
        'unit_price', si.unit_price,
        'line_total', si.line_total
      ) order by si.id)
      from sale_items si
      left join products p on p.id = si.product_id
      left join units u on u.id = si.unit_id
      where si.sale_id = s.id
    ), '[]'::jsonb)
  ) into v_result
  from sales s
  left join customers c on c.id = s.customer_id
  where s.id = p_sale_id and s.company_id = p_company_id;

  return v_result;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_sales(p_company_id uuid, p_sales_rep_id uuid, p_from_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100)
 RETURNS TABLE(id uuid, invoice_number text, customer_id uuid, customer_name text, sale_date timestamp with time zone, subtotal numeric, discount numeric, total numeric, paid_amount numeric, payment_status text, status text, item_count integer, confirmed_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (coalesce(public.current_sales_rep_id(p_company_id) = p_sales_rep_id,
                   false)
          or public.has_company_role(p_company_id,
                                     array['owner','admin','manager'])) then
    raise exception 'الوصول لمبيعات المندوب ده مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

  return query
    select
      s.id,
      s.invoice_number,
      s.customer_id,
      coalesce(c.name, 'عميل نقدي'),
      s.sale_date,
      coalesce(s.subtotal, 0),
      coalesce(s.discount, 0),
      coalesce(s.total, 0),
      coalesce(s.paid_amount, 0),
      s.payment_status,
      s.status,
      coalesce((select count(*) from sale_items si where si.sale_id = s.id), 0)::integer,
      s.confirmed_at
    from sales s
    left join customers c on c.id = s.customer_id
    where s.company_id = p_company_id
      and s.sales_rep_id = p_sales_rep_id
      and s.status <> 'draft'
      and (p_from_date is null or s.sale_date >= p_from_date)
      and (p_to_date is null or s.sale_date <= p_to_date)
      and (
        p_search is null or p_search = ''
        or s.invoice_number ilike '%' || p_search || '%'
        or coalesce(c.name, '') ilike '%' || p_search || '%'
      )
    order by s.sale_date desc
    limit p_limit;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_stock_requests(p_company_id uuid)
 RETURNS TABLE(id uuid, items jsonb, status text, admin_notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_rep_id uuid;
begin
  select sr.id into v_rep_id from public.sales_reps sr
  where sr.user_id = auth.uid() and sr.company_id = p_company_id and sr.is_active = true;
  if v_rep_id is null then raise exception 'Not an active rep'; end if;

  return query
    select r.id,
      (select jsonb_agg(jsonb_build_object(
          'product_id', p.id, 'product_name', p.name,
          'quantity', (i->>'quantity')::numeric))
       from jsonb_array_elements(r.items) i
       join public.products p on p.id = (i->>'product_id')::uuid) as items_list,
      r.status, r.admin_notes, r.created_at
    from public.custody_stock_requests r
    where r.sales_rep_id = v_rep_id
    order by r.created_at desc;
end $function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_targets_commissions(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_base    jsonb;
  v_rep_id  uuid;
  v_month   date := date_trunc('month', current_date)::date;
  v_target  numeric;
  v_rate    numeric;
  v_history jsonb;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_base := public.get_rep_targets_commissions_base(p_company_id, p_sales_rep_id);

  select rep_id into v_rep_id
  from public.sales_reps
  where id = p_sales_rep_id and company_id = p_company_id;

  v_target := coalesce(
    public.rep_target_value(
      p_company_id, p_sales_rep_id, v_rep_id, 'monthly_target', v_month),
    (v_base->>'target')::numeric,
    0);
  v_rate := coalesce(
    public.rep_target_value(
      p_company_id, p_sales_rep_id, v_rep_id, 'net_sales_commission', v_month),
    (v_base->>'commission_rate')::numeric,
    0);

  -- كل شهر في السجل بياخد هدفه ونسبته هو، مش هدف النهاردة
  select coalesce(
           jsonb_agg(
             elem || jsonb_build_object(
               'target', coalesce(
                 public.rep_target_value(
                   p_company_id, p_sales_rep_id, v_rep_id, 'monthly_target',
                   ((elem->>'month') || '-01')::date),
                 (v_base->>'target')::numeric, 0),
               'commission_rate', coalesce(
                 public.rep_target_value(
                   p_company_id, p_sales_rep_id, v_rep_id,
                   'net_sales_commission',
                   ((elem->>'month') || '-01')::date),
                 (v_base->>'commission_rate')::numeric, 0),
               'commission_due', round(
                 coalesce((elem->>'net_sales')::numeric, 0)
                 * coalesce(
                     public.rep_target_value(
                       p_company_id, p_sales_rep_id, v_rep_id,
                       'net_sales_commission',
                       ((elem->>'month') || '-01')::date),
                     (v_base->>'commission_rate')::numeric, 0)
                 / 100.0, 2)
             )
             order by (elem->>'month') desc
           ),
           '[]'::jsonb
         )
    into v_history
  from jsonb_array_elements(
         coalesce(v_base->'monthly_history', '[]'::jsonb)
       ) as elem;

  return v_base || jsonb_build_object(
    'target',          v_target,
    'commission_rate', v_rate,
    'monthly_history', v_history
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_targets_commissions_base(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  return (
    with
      v_period as (
        select
          date_trunc('month', now())::date as month_start,
          (date_trunc('month', now()) + interval '1 month - 1 day')::date as month_end,
          now()::date as today
      ),
      v_rep as (
        select
          sr.id as sales_rep_id,
          coalesce(r.target, 0) as target,
          coalesce(r.commission, 0) as commission_rate
        from public.sales_reps sr
        left join public.reps r on r.id = sr.rep_id
        where sr.id = p_sales_rep_id
          and sr.company_id = p_company_id
        limit 1
      ),
      v_sales as (
        select date_trunc('month', sale_date)::date as month,
               sum(total) as gross_sales, count(*) as invoices
        from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= date_trunc('month', now()) - interval '5 months'
        group by date_trunc('month', sale_date)::date
      ),
      v_returns as (
        select date_trunc('month', return_date)::date as month,
               sum(total) as returns
        from public.sale_returns
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status       = 'confirmed'
          and return_date >= date_trunc('month', now()) - interval '5 months'
        group by date_trunc('month', return_date)::date
      ),
      v_monthly as (
        select
          coalesce(s.month, r.month) as month,
          coalesce(s.gross_sales, 0) as gross_sales,
          coalesce(r.returns, 0) as returns,
          coalesce(s.invoices, 0) as invoices,
          (coalesce(s.gross_sales, 0) - coalesce(r.returns, 0)) as net_sales
        from v_sales s
        full outer join v_returns r on r.month = s.month
      )
    select jsonb_build_object(
      'target',            coalesce((select target          from v_rep), 0),
      'commission_rate',   coalesce((select commission_rate from v_rep), 0),
      'current_month',     (select to_char(month_start, 'YYYY-MM') from v_period),
      'current_gross_sales', coalesce((
        select gross_sales from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_returns', coalesce((
        select returns from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_net_sales', coalesce((
        select net_sales from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_invoices', coalesce((
        select invoices from v_monthly where month = (select month_start from v_period)
      ), 0),
      'days_in_month',     (select extract(day from month_end)::int from v_period),
      'days_elapsed',      (select extract(day from today)::int from v_period),
      'monthly_history', coalesce((
        select jsonb_agg(row_to_json(m) order by m.month desc) from (
          select to_char(month, 'YYYY-MM') as month,
                 gross_sales, returns, net_sales, invoices
          from v_monthly order by month desc limit 6
        ) m
      ), '[]'::jsonb)
    )
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_visit_followups(p_company_id uuid, p_sales_rep_id uuid, p_days integer DEFAULT 7)
 RETURNS TABLE(kind text, customer_id uuid, customer_name text, phone text, balance numeric, last_visit_at timestamp with time zone, last_outcome text, plan_id uuid, plan_date date)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_days integer := greatest(1, coalesce(p_days, 7));
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  -- (أ) محتاجين زيارة: عليه رصيد أو ما اتزارش من المدة، ولسه مش في خطة النهاردة
  select 'due'::text,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         null::uuid,
         null::date
    from public.customers c
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = c.company_id
         and v.sales_rep_id = p_sales_rep_id
         and v.customer_id = c.id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where c.company_id = p_company_id
     and c.is_active = true
     and (
       coalesce(c.balance, 0) > 0
       or lv.last_visit_at is null
       or lv.last_visit_at < now() - make_interval(days => v_days)
     )
     and not exists (
       select 1 from public.sales_rep_visits vt
        where vt.company_id = c.company_id
          and vt.sales_rep_id = p_sales_rep_id
          and vt.customer_id = c.id
          and vt.visit_date::date = current_date
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = p_sales_rep_id
          and pl.customer_id = c.id
          and pl.plan_date = current_date
          and pl.status = 'planned'
     )
   order by coalesce(c.balance, 0) desc, lv.last_visit_at nulls first
   limit 30;

  return query
  -- (ب) زيارات مخططة ما تمتش (آخر 14 يوم)
  select 'missed'::text,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         pl.id,
         pl.plan_date
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where pl.company_id = p_company_id
     and pl.sales_rep_id = p_sales_rep_id
     and pl.status = 'planned'
     and pl.plan_date < current_date
     and pl.plan_date >= current_date - 14
   order by pl.plan_date desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_visit_plan(p_company_id uuid, p_sales_rep_id uuid, p_date date DEFAULT CURRENT_DATE, p_lat numeric DEFAULT NULL::numeric, p_lng numeric DEFAULT NULL::numeric)
 RETURNS TABLE(plan_id uuid, customer_id uuid, customer_name text, phone text, balance numeric, last_visit_at timestamp with time zone, distance_km numeric, source text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_today date := coalesce(p_date, current_date);
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- التوليد التلقائي: 20 عميل كحد أقصى في اليوم، الأهم أولًا.
  insert into public.rep_visit_plan
    (company_id, sales_rep_id, customer_id, plan_date, source)
  select p_company_id, p_sales_rep_id, c.id, v_today, 'auto'
    from public.customers c
   where c.company_id = p_company_id
     and c.is_active = true
     and (
       coalesce(c.balance, 0) > 0
       or not exists (
         select 1 from public.sales_rep_visits v
          where v.company_id = c.company_id
            and v.sales_rep_id = p_sales_rep_id
            and v.customer_id = c.id
            and v.visit_date >= v_today - interval '7 days'
       )
     )
     and not exists (
       select 1 from public.sales_rep_visits v2
        where v2.company_id = c.company_id
          and v2.sales_rep_id = p_sales_rep_id
          and v2.customer_id = c.id
          and v2.visit_date::date = v_today
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = p_sales_rep_id
          and pl.customer_id = c.id
          and pl.plan_date = v_today
     )
   order by coalesce(c.balance, 0) desc, c.name
   limit 20
  on conflict do nothing;

  return query
  select pl.id,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         case
           when p_lat is not null and p_lng is not null
                and c.latitude is not null and c.longitude is not null
           then round((
             6371 * acos(
               least(1, greatest(-1,
                 sin(radians(c.latitude)) * sin(radians(p_lat))
                 + cos(radians(c.latitude)) * cos(radians(p_lat))
                 * cos(radians(c.longitude - p_lng))
               ))
             )
           )::numeric, 1)
           else null
         end as distance_km,
         pl.source
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    left join lateral (
      select max(v.visit_date) as last_visit_at
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
    ) lv on true
   where pl.company_id = p_company_id
     and pl.sales_rep_id = p_sales_rep_id
     and pl.plan_date = v_today
     and pl.status = 'planned'
   order by distance_km nulls last, coalesce(c.balance, 0) desc, c.name;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_visits(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, visit_date timestamp with time zone, latitude numeric, longitude numeric, purpose text, notes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_tz      text;
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_ts := case when p_from_date is null then null
                    else (p_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when p_to_date is null then null
                    else ((p_to_date + 1)::timestamp at time zone v_tz) end;

  return query
    select
      v.id, v.customer_id, c.name as customer_name, v.visit_date,
      v.latitude, v.longitude, v.purpose, v.notes
    from public.sales_rep_visits v
    left join public.customers c
      on c.id = v.customer_id and c.company_id = v.company_id
    where v.company_id    = p_company_id
      and v.sales_rep_id  = p_sales_rep_id
      and (v_from_ts is null or v.visit_date >= v_from_ts)
      and (v_to_ts   is null or v.visit_date <  v_to_ts)
    order by v.visit_date desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_rep_visits_v2(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, visit_date timestamp with time zone, latitude numeric, longitude numeric, purpose text, notes text, outcome text, sale_id uuid, payment_id uuid, invoice_number text, payment_amount numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  select
    v.id,
    v.customer_id,
    c.name,
    v.visit_date,
    v.latitude,
    v.longitude,
    v.purpose,
    v.notes,
    v.outcome,
    v.sale_id,
    v.payment_id,
    s.invoice_number,
    -- مبلغ التحصيل لو الزيارة اتولد عنها إيصال، وإلا إجمالي الفاتورة
    -- (الفاتورة الملغية ما بتتحسبش)
    coalesce(
      cp.amount,
      case
        when s.id is not null and coalesce(s.status, '') <> 'cancelled' then s.total
      end
    ) as payment_amount
  from public.sales_rep_visits v
  left join public.customers c
    on c.id = v.customer_id and c.company_id = v.company_id
  left join public.sales s
    on s.id = v.sale_id and s.company_id = v.company_id
  left join public.customer_payments cp
    on cp.id = v.payment_id and cp.company_id = v.company_id
  where v.company_id   = p_company_id
    and v.sales_rep_id = p_sales_rep_id
    and (p_from_date is null or v.visit_date::date >= p_from_date)
    and (p_to_date   is null or v.visit_date::date <= p_to_date)
  order by v.visit_date desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_returnable_sale_items(p_company_id uuid, p_sale_id uuid)
 RETURNS TABLE(id uuid, product_id uuid, product_name text, unit_id uuid, unit_name text, quantity numeric, already_returned numeric, unit_price numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      si.id, si.product_id, p.name as product_name,
      si.unit_id, u.name as unit_name, si.quantity,
      coalesce((
        select sum(sri.quantity)
        from public.sale_return_items sri
        join public.sale_returns sr on sr.id = sri.return_id
        where sri.sale_item_id = si.id and sr.status = 'confirmed'
      ), 0) as already_returned,
      si.unit_price
    from public.sale_items si
    join public.products p on p.id = si.product_id
    left join public.units u on u.id = si.unit_id
    where si.sale_id    = p_sale_id
      and si.company_id = p_company_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_returnable_sales(p_company_id uuid, p_customer_id uuid, p_limit integer DEFAULT 20)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, customer_id uuid, customer_name text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.customer_id, c.name
    from public.sales s
    left join public.customers c
      on c.id = s.customer_id and c.company_id = s.company_id
    where s.company_id  = p_company_id
      and s.customer_id = p_customer_id
      and s.status      = 'confirmed'
    order by s.sale_date desc
    limit coalesce(p_limit, 20);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_super_admin_overview()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_is_admin boolean;
    v_total_companies int;
    v_active_companies int;
    v_suspended_companies int;
    v_total_users int;
    v_total_invoices int;
    v_total_revenue numeric;
    v_total_expenses numeric;
    v_net_profit numeric;
    v_recent_companies json;
BEGIN
    SELECT is_platform_admin INTO v_is_admin FROM public.profiles WHERE user_id = auth.uid();
    IF NOT COALESCE(v_is_admin, false) THEN
        RAISE EXCEPTION 'Access denied. Platform admin only.';
    END IF;

    SELECT count(*) INTO v_total_companies FROM public.companies;
    SELECT count(*) INTO v_active_companies FROM public.companies WHERE is_active = true;
    SELECT count(*) INTO v_suspended_companies FROM public.companies WHERE is_active = false;
    
    SELECT count(*) INTO v_total_users FROM auth.users;
    SELECT count(*) INTO v_total_invoices FROM public.sales;

    -- الإيرادات
    SELECT COALESCE(sum(amount), 0) INTO v_total_revenue FROM public.subscription_payments;
    
    -- المصروفات
    SELECT COALESCE(sum(amount), 0) INTO v_total_expenses FROM public.operating_expenses;
    
    -- صافي الربح
    v_net_profit := v_total_revenue - v_total_expenses;

    SELECT json_agg(t) INTO v_recent_companies
    FROM (
        SELECT id, name, created_at, is_active
        FROM public.companies
        ORDER BY created_at DESC
        LIMIT 5
    ) t;

    RETURN json_build_object(
        'total_companies', v_total_companies,
        'active_companies', v_active_companies,
        'suspended_companies', v_suspended_companies,
        'total_users', v_total_users,
        'total_invoices', v_total_invoices,
        'total_revenue', v_total_revenue,
        'total_expenses', v_total_expenses,
        'net_profit', v_net_profit,
        'recent_companies', COALESCE(v_recent_companies, '[]'::json)
    );
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_sync_overview()
 RETURNS TABLE(devices_total integer, devices_active_24h integer, devices_active_7d integer, devices_stale_30d integer, devices_never_synced integer, invoices_with_device integer, invoices_synced integer, invoices_pending integer, computed_at timestamp with time zone, devices json)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_computed_at timestamptz := now();
BEGIN
    -- التحقق من صلاحية أدمن المنصة
    IF NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE user_id = auth.uid() AND is_platform_admin = true
    ) THEN
        RAISE EXCEPTION 'Access denied. Platform admin only.' USING ERRCODE = '42501';
    END IF;

    RETURN QUERY
    WITH device_stats AS (
        -- نستخدم client_uuid كمعرف للجهاز، و updated_at كوقت للمزامنة
        SELECT
            COALESCE(s.client_uuid::text, 'unknown') AS device_id,
            c.name AS company_name,
            count(s.id)::int AS invoices_count,
            max(s.updated_at) AS last_sync_at,
            max(s.created_at) AS last_activity_at
        FROM public.sales s
        LEFT JOIN public.companies c ON c.id = s.company_id
        WHERE s.client_uuid IS NOT NULL
        GROUP BY s.client_uuid, c.name
    ),
    device_list AS (
        SELECT
            ds.device_id,
            ds.company_name,
            ds.invoices_count,
            ds.last_sync_at,
            ds.last_activity_at
        FROM device_stats ds
    )
    SELECT
        -- إحصائيات الأجهزة
        (SELECT count(*)::int FROM device_list) AS devices_total,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at >= v_computed_at - interval '24 hours') AS devices_active_24h,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at >= v_computed_at - interval '7 days') AS devices_active_7d,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at < v_computed_at - interval '30 days') AS devices_stale_30d,
        0 AS devices_never_synced, -- لا يوجد عمود لمعرفة إذا لم يزامن أبداً
        -- إحصائيات الفواتير
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL) AS invoices_with_device,
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL AND status = 'confirmed') AS invoices_synced,
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL AND status != 'confirmed') AS invoices_pending,
        -- وقت الحساب
        v_computed_at AS computed_at,
        -- قائمة الأجهزة
        COALESCE(
            json_agg(
                json_build_object(
                    'device_id', dl.device_id,
                    'company_name', dl.company_name,
                    'invoices_count', dl.invoices_count,
                    'last_sync_at', dl.last_sync_at,
                    'last_activity_at', dl.last_activity_at
                )
            ) FILTER (WHERE dl.device_id IS NOT NULL),
            '[]'::json
        ) AS devices
    FROM device_list dl;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.get_user_tenant_id()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare
    v_tenant_id uuid;
begin
    select tenant_id into v_tenant_id
    from public.profiles
    where id = auth.uid();
    return v_tenant_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_account_ledger(p_company_id uuid, p_account_code text, p_from date, p_to date)
 RETURNS TABLE(entry_id uuid, entry_no bigint, entry_date timestamp with time zone, source_type text, memo text, debit numeric, credit numeric, running numeric, opening_balance numeric, normal_side text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with account as (
    select a.id, a.normal_side
      from public.gl_accounts a
     where a.company_id = p_company_id
       and a.code = p_account_code
     limit 1
  ),
  opening as (
    select coalesce(
             sum(
               case when (select normal_side from account) = 'debit'
                    then l.debit - l.credit
                    else l.credit - l.debit
               end
             ), 0) as amount
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and l.account_id = (select id from account)
       and e.status = 'posted'
       and e.reversal_of is null
       and (e.entry_date::date) < p_from
  ),
  rows_in_window as (
    select e.id            as entry_id,
           e.entry_no      as entry_no,
           e.entry_date    as entry_date,
           e.source_type   as source_type,
           coalesce(l.memo, e.memo) as memo,
           l.debit         as debit,
           l.credit        as credit,
           case when (select normal_side from account) = 'debit'
                then l.debit - l.credit
                else l.credit - l.debit
           end             as delta,
           l.line_no       as line_no
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and l.account_id = (select id from account)
       and e.status = 'posted'
       and e.reversal_of is null
       and (e.entry_date::date) >= p_from
       and (e.entry_date::date) <= p_to
  )
  select r.entry_id,
         r.entry_no,
         r.entry_date,
         r.source_type,
         r.memo,
         r.debit,
         r.credit,
         (select amount from opening)
           + sum(r.delta) over (
               order by r.entry_date, r.entry_no, r.line_no
               rows between unbounded preceding and current row
             ) as running,
         (select amount from opening) as opening_balance,
         (select normal_side from account) as normal_side
    from rows_in_window r
   order by r.entry_date, r.entry_no, r.line_no;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_active_entry_id(p_company_id uuid, p_source_type text, p_source_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id
    from public.gl_journal_entries
   where company_id = p_company_id
     and source_type = p_source_type
     and source_id = p_source_id
     and reversal_of is null
     and reversed_by is null
   order by entry_no desc
   limit 1;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_add_document_cost(p_source_type text, p_source_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
     and reversed_by is null
     and status = 'posted'
   order by entry_no desc
   limit 1;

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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_advance_backfill_preview()
 RETURNS TABLE(company_id uuid, cash_rows bigint, cash_total numeric, salary_rows bigint, salary_total numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_advance_cash_lines(p_company_id uuid, p_cash_account_id uuid, p_direction text, p_amount numeric, p_memo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_backfill_advances(p_company_id uuid)
 RETURNS TABLE(posted integer, failed integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_backfill_all(p_from timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(company_id uuid, company_name text, document text, posted integer, failed integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return query
    select d.company_id, d.company_name, d.document, d.posted, d.failed
      from public.gl_backfill_all_documents(p_from) d;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_backfill_all_documents(p_from timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(company_id uuid, company_name text, document text, posted integer, created integer, existing integer, failed integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company record;
  v_row     record;
begin
  for v_company in
    select c.id, c.name
      from public.companies c
     where (auth.uid() is null
            or (public.is_company_member(c.id)
                and public.has_permission(c.id, 'accounting.manage')))
       and public.gl_ready(c.id)
     order by c.name
  loop
    for v_row in
      select * from public.gl_backfill_company_documents(v_company.id, p_from)
    loop
      company_id := v_company.id;
      company_name := v_company.name;
      document := v_row.document;
      posted := v_row.posted;
      created := v_row.created;
      existing := v_row.existing;
      failed := v_row.failed;
      return next;
    end loop;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_backfill_company(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(document text, posted integer, failed integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- نفس استثناء الـSQL Editor/service_role (و`anon` مسحوب منها المنح).
  if not (auth.uid() is null
          or (public.is_company_member(p_company_id)
              and public.has_permission(p_company_id, 'accounting.manage'))) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;
  return query
    select d.document, d.posted, d.failed
      from public.gl_backfill_company_documents(p_company_id, p_from) d;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_backfill_company_documents(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(document text, posted integer, created integer, existing integer, failed integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row     record;
  v_rec     record;
  v_type    text;
  v_types   text[];
  v_out     jsonb := '[]'::jsonb;
  v_before  jsonb := '{}'::jsonb;
  v_after   jsonb := '{}'::jsonb;
  v_created int;
begin
  -- استثناء `auth.uid() is null` ده للـSQL Editor وservice_role بس: التنفيذ
  -- اليدوي من غير مستخدم مسجّل لازم يقدر يعمل backfill. و`anon` ممنوع ياخد
  -- EXECUTE على الدالة دي — الطلب المجهول بيبقى uid بتاعه null، فلو الـanon
  -- عنده EXECUTE هيعدي من الاستثناء ده ويترحّل قيود من غير أي هوية.
  -- (المنح تحت: authenticated بس، والـrevoke من anon في نفس البلوك.)
  if not (auth.uid() is null
          or (public.is_company_member(p_company_id)
              and public.has_permission(p_company_id, 'accounting.manage'))) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;
  if not public.gl_ready(p_company_id) then
    raise exception 'Company % has no chart of accounts', p_company_id
      using errcode = '22023';
  end if;

  -- snapshot قبل: عدد القيود القائمة لكل source_type.
  select coalesce(jsonb_object_agg(t.source_type, t.n), '{}'::jsonb)
    into v_before
    from (
      select e.source_type, count(*)::int as n
        from public.gl_journal_entries e
       where e.company_id = p_company_id
         and e.reversal_of is null
       group by e.source_type
    ) t;

  for v_row in
    select * from public._gl_backfill_company_core(p_company_id, p_from)
  loop
    v_types := case v_row.document
                 when 'sales' then array['sale']
                 when 'sale_returns' then array['sale_return']
                 when 'purchases' then array['purchase']
                 when 'expenses' then array['expense']
                 when 'customer_payments' then array['customer_payment']
                 when 'supplier_payments' then array['supplier_payment']
                 else array[]::text[]
               end;
    v_out := v_out || jsonb_build_object(
      'document', v_row.document,
      'posted', v_row.posted,
      'failed', v_row.failed,
      'types', to_jsonb(v_types)
    );
  end loop;

  for v_row in
    select * from public.gl_backfill_purchase_returns(p_company_id, p_from)
  loop
    v_out := v_out || jsonb_build_object(
      'document', 'purchase_returns',
      'posted', v_row.posted,
      'failed', v_row.failed,
      'types', to_jsonb(array['purchase_return']::text[])
    );
  end loop;

  for v_row in
    select * from public._gl_backfill_payroll(p_company_id, p_from)
  loop
    v_out := v_out || jsonb_build_object(
      'document', 'payroll_accrual',
      'posted', v_row.posted,
      'failed', v_row.failed,
      'types', to_jsonb(array['payroll', 'payroll_payment']::text[])
    );
  end loop;

  -- snapshot بعد، والفرق لكل document هو الجديد فعلًا.
  select coalesce(jsonb_object_agg(t.source_type, t.n), '{}'::jsonb)
    into v_after
    from (
      select e.source_type, count(*)::int as n
        from public.gl_journal_entries e
       where e.company_id = p_company_id
         and e.reversal_of is null
       group by e.source_type
    ) t;

  for v_rec in select value from jsonb_array_elements(v_out)
  loop
    document := v_rec->>'document';
    posted := coalesce((v_rec->>'posted')::int, 0);
    failed := coalesce((v_rec->>'failed')::int, 0);

    v_created := 0;
    for v_type in select jsonb_array_elements_text(v_rec->'types')
    loop
      v_created := v_created + greatest(
        0,
        coalesce((v_after->>v_type)::int, 0) - coalesce((v_before->>v_type)::int, 0)
      );
    end loop;

    created := v_created;
    existing := greatest(0, posted - v_created);
    return next;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_backfill_purchase_returns(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(posted integer, failed integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_balance_sheet(p_company_id uuid, p_as_of date)
 RETURNS TABLE(section text, code text, name text, amount numeric, sort_key integer)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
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
       and e.reversal_of is null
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
       and e.reversal_of is null
     and e.entry_date::date < v_fy_start;

  select coalesce(sum(l.credit - l.debit), 0) into v_current
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_cash_code_for_cash_account(p_company_id uuid, p_cash_account_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text;
  v_type text;
begin
  if p_cash_account_id is not null then
    -- كود الحساب نفسه بيتقدّم: حساب عهدة مندوب مرحّل على 1203 مش على 1101.
    select ca.gl_code into v_code
      from public.cash_accounts ca
     where ca.id = p_cash_account_id
       and ca.company_id = p_company_id;
    if v_code is not null then
      return v_code;
    end if;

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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_cash_code_for_method(p_company_id uuid, p_method text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_cash_movement_has_entry(p_cash_transaction_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.cash_transactions ct
      join public.gl_journal_entries e
        on e.company_id = ct.company_id
       and e.reversal_of is null
     where ct.id = p_cash_transaction_id
       and (
         -- manual: المفتاح هو رقم الحركة.
         (ct.source_type = 'manual'
          and e.source_type = 'cash_manual'
          and e.source_id = ct.id)

         -- advance: رقم الحركة في المسار الحالي، ومستند السلفة في مسارات
         -- أقدم/تانية — بنقبل الاتنين.
         or (ct.source_type = 'advance'
             and e.source_type = 'advance'
             and e.source_id in (ct.id, ct.source_id))

         -- transfer: المفتاح المشترك بين الرجلين.
         or (ct.source_type = 'transfer'
             and e.source_type = 'transfer'
             and e.source_id = ct.source_id)

         -- تحويل العهدة: المفتاح هو رقم رجل الـout.
         or (ct.source_type in ('custody_transfer_in', 'custody_transfer_out')
             and e.source_type = 'custody_transfer'
             and e.source_id in (
               select ct2.id
                 from public.cash_transactions ct2
                where ct2.company_id = ct.company_id
                  and ct2.source_type in ('custody_transfer_in', 'custody_transfer_out')
                  and ct2.reference = ct.reference
             ))

         -- الحركات المرتبطة بمستند: القيد مفتاحه رقم المستند.
         or (ct.source_type in (
               'sale', 'sale_return',
               'purchase', 'purchase_return',
               'customer_payment', 'customer_refund',
               'supplier_payment', 'supplier_refund',
               'expense', 'salary'
             )
             and ct.source_id is not null
             and e.source_id = ct.source_id)

         -- الرصيد الافتتاحي: قيد واحد للشركة.
         or (ct.source_type = 'opening'
             and e.source_type = 'opening'
             and e.source_id = ct.company_id)
       )
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_cash_reconciliation(p_company_id uuid)
 RETURNS TABLE(account_id uuid, account_name text, account_type text, gl_code text, gl_name text, drawer_total numeric, gl_total numeric, difference numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.view')
          and public.has_permission(p_company_id, 'cash.view')) then
    raise exception
      'Permission denied: % needs membership, accounting.view and cash.view',
      p_company_id
      using errcode = '42501';
  end if;

  return query
  with drawer as (
    select ct.account_id,
           coalesce(sum(case when ct.direction = 'in' then ct.amount
                             else -ct.amount end), 0)::numeric as total
      from public.cash_transactions ct
     where ct.company_id = p_company_id
     group by ct.account_id
  ),
  acct as (
    select ca.id, ca.name, ca.type,
           coalesce(
             ca.gl_code,
             (select a.code from public.gl_accounts a
               where a.company_id = ca.company_id
                 and a.cash_account_id = ca.id
               limit 1),
             case when ca.type is not null and ca.type <> 'cash' then '1102'
                  else '1101' end
           ) as code
      from public.cash_accounts ca
     where ca.company_id = p_company_id
  ),
  ledger as (
    select a.code,
           max(a.name) as gl_name,
           coalesce(sum(case when e.id is null then 0
                             else l.debit - l.credit end), 0)::numeric as total
      from public.gl_accounts a
      left join public.gl_journal_lines l on l.account_id = a.id
      left join public.gl_journal_entries e
             on e.id = l.entry_id
            and e.status = 'posted'
            and e.reversal_of is null
     where a.company_id = p_company_id
     group by a.code
  ),
  shared as (
    select ac.code
      from acct ac
     group by ac.code
    having count(*) > 1
  )
  select ac.id,
         ac.name,
         ac.type,
         ac.code,
         lg.gl_name,
         coalesce(d.total, 0),
         case when sh.code is null then coalesce(lg.total, 0) end,
         case when sh.code is null
              then coalesce(d.total, 0) - coalesce(lg.total, 0) end
    from acct ac
    left join drawer d on d.account_id = ac.id
    left join ledger lg on lg.code = ac.code
    left join shared sh on sh.code = ac.code

  union all

  select null::uuid,
         'إجمالي ' || sh.code || ' (' || count(*) || ' حساب)'::text,
         null::text,
         sh.code,
         max(lg.gl_name),
         coalesce(sum(d.total), 0),
         coalesce(max(lg.total), 0),
         coalesce(sum(d.total), 0) - coalesce(max(lg.total), 0)
    from shared sh
    join acct ac on ac.code = sh.code
    left join drawer d on d.account_id = ac.id
    left join ledger lg on lg.code = sh.code
   group by sh.code

  union all

  -- حركات الخزنة اللي مالهاش حساب خزنة أصلًا: بتتعرض بدل ما تسقط.
  select null::uuid,
         'حركات بدون حساب خزنة'::text,
         null::text,
         null::text,
         null::text,
         coalesce(d.total, 0),
         null::numeric,
         null::numeric
    from drawer d
   where d.account_id is null

   order by 3 nulls last, 2;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_check_entry_balanced()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_check_line_company()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_code_for_cash_type(p_type text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when p_type = 'card' then '1102'
    when p_type = 'bank' then '1102'
    when p_type = 'instapay' then '1102'
    else '1101'
  end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_create_account(p_company_id uuid, p_code text, p_name text, p_kind text, p_normal_side text, p_parent_code text DEFAULT NULL::text, p_is_postable boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_parent uuid;
  v_id     uuid;
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_customer_payment_lines(p_payment customer_payments)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(
    jsonb_build_object('account',
      coalesce(
        -- حساب الحركة النقدية اللي التحصيل ده اتسجل عليها فعلاً.
        (select case when ct.account_id is not null
                     then public.gl_cash_code_for_cash_account(p_payment.company_id, ct.account_id)
                     else public.gl_cash_code_for_method(p_payment.company_id, p_payment.method)
                end
           from public.cash_transactions ct
          where ct.company_id  = p_payment.company_id
            and ct.source_type = 'customer_payment'
            and ct.source_id   = p_payment.id
          order by ct.created_at
          limit 1),
        -- مفيش حركة نقدية (تحصيل قديم أو بلا صندوق): طريقة الدفع زي الأول.
        public.gl_cash_code_for_method(p_payment.company_id, p_payment.method)),
      'debit', p_payment.amount, 'credit', 0),
    jsonb_build_object('account', '1201', 'debit', 0, 'credit', p_payment.amount)
      || public.gl_party('customer', p_payment.customer_id)
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_document_has_value(p_source_type text, p_source_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_amount numeric;
begin
  if p_source_id is null then
    return false;
  end if;

  case p_source_type
    when 'sale' then
      select total into v_amount from public.sales where id = p_source_id;
    when 'sale_return' then
      select total into v_amount from public.sale_returns where id = p_source_id;
    when 'purchase' then
      select total into v_amount from public.purchases where id = p_source_id;
    when 'purchase_return' then
      select total into v_amount from public.purchase_returns where id = p_source_id;
    when 'expense' then
      select amount into v_amount from public.expenses where id = p_source_id;
    when 'customer_payment' then
      select amount into v_amount from public.customer_payments where id = p_source_id;
    when 'supplier_payment' then
      select amount into v_amount from public.supplier_payments where id = p_source_id;
    when 'payroll', 'payroll_payment' then
      select net_amount into v_amount from public.employee_salaries where id = p_source_id;
    else
      return true;
  end case;

  return coalesce(v_amount, 0) > 0;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_ensure_advance_account(p_company_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.gl_accounts where company_id = p_company_id) then
    -- مفيش شجرة أصلًا: مفيش ترحيل، فمفيش حساب نضيفه.
    return;
  end if;
  insert into public.gl_accounts (company_id, code, name, kind, normal_side)
  values (p_company_id, '1202', 'سلف الموظفين', 'asset', 'debit')
  on conflict (company_id, code) do nothing;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_ensure_cash_movement_accounts(p_company_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.gl_accounts where company_id = p_company_id) then
    return;
  end if;

  insert into public.gl_accounts (company_id, code, name, kind, normal_side)
  values
    (p_company_id, '1203', 'عهد وأمانات الموظفين', 'asset', 'debit'),
    (p_company_id, '1299', 'حركات خزنة غير مصنفة',  'asset', 'debit')
  on conflict (company_id, code) do nothing;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_expense_lines(p_expense expenses)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(
    jsonb_build_object('account', '5201', 'debit', p_expense.amount, 'credit', 0,
                       'memo', p_expense.description),
    jsonb_build_object('account',
      public.gl_cash_code_for_method(p_expense.company_id, p_expense.payment_method),
      'debit', 0, 'credit', p_expense.amount)
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_fiscal_year_start(p_company_id uuid, p_date date)
 RETURNS date
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_fix_line_party()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_fix_purchase_double_credit(p_company_ids uuid[], p_dry_run boolean DEFAULT true)
 RETURNS TABLE(company_id uuid, supplier_id uuid, cash_code text, amount numeric, invoices integer, action text, note text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r       record;
  v_entry uuid;
begin
  if p_company_ids is null or coalesce(array_length(p_company_ids, 1), 0) = 0 then
    raise exception 'لازم تحدد الشركات صريح — مفيش تصحيح على «كل الشركات»'
      using errcode = '22023';
  end if;

  -- كل شركة في القائمة لازم يكون المُنادي عضو فيها.
  if exists (
    select 1 from unnest(p_company_ids) c(id)
     where not public.is_company_member(c.id)
  ) then
    raise exception 'مفيش صلاحية على شركة من الشركات المطلوبة'
      using errcode = '42501';
  end if;

  for r in
    select p.company_id,
           p.supplier_id,
           coalesce(
             (select public.gl_cash_code_for_cash_account(p.company_id, ct.account_id)
                from public.cash_transactions ct
               where ct.company_id = p.company_id
                 and ct.source_type = 'supplier_payment'
                 and ct.source_id = sp.id
               order by ct.created_at
               limit 1),
             '1101') as cash_code,
           sum(sp.amount) as amt,
           count(distinct p.id) as invoices
      from public.purchases p
      join public.supplier_payments sp on sp.purchase_id = p.id
     where p.company_id = any (p_company_ids)
       and p.status <> 'cancelled'
       and coalesce(sp.amount, 0) > 0
       -- القيدين لازم يكونوا موجودين فعلًا، وإلا مفيش خصم مزدوج.
       and exists (
         select 1 from public.gl_journal_entries e
          where e.company_id = p.company_id
            and e.source_type = 'purchase'
            and e.source_id = p.id
            and e.reversal_of is null)
       and exists (
         select 1 from public.gl_journal_entries e
          where e.company_id = p.company_id
            and e.source_type = 'supplier_payment'
            and e.source_id = sp.id
            and e.reversal_of is null)
     group by p.company_id, p.supplier_id, 3
    having sum(sp.amount) > 0
  loop
    company_id  := r.company_id;
    supplier_id := r.supplier_id;
    cash_code   := r.cash_code;
    amount      := r.amt;
    invoices    := r.invoices;

    if p_dry_run then
      action := 'would_post';
      note   := null;
      return next;
      continue;
    end if;

    begin
      v_entry := public._gl_post_entry_core(
        r.company_id,
        now(),
        'cash_manual',
        md5(r.company_id::text || coalesce(r.supplier_id::text, '-') || r.cash_code
            || 'purchase-double-fix-20261215')::uuid,
        jsonb_build_array(
          jsonb_build_object('account', r.cash_code, 'debit', r.amt, 'credit', 0,
                             'memo', 'تصحيح: دفعة شراء خصمت الخزنة مرتين'),
          jsonb_build_object('account', '2201', 'debit', 0, 'credit', r.amt,
                             'memo', 'تصحيح: دفعة شراء خصمت الخزنة مرتين')
            || public.gl_party('supplier', r.supplier_id)
        ),
        'تصحيح خصم مزدوج لدفعة شراء',
        null
      );

      if v_entry is null then
        action := 'skipped';
        note   := 'مفيش قيد اتكوّن';
      else
        action := 'posted';
        note   := format('قيد %s', v_entry);
      end if;
    exception when others then
      action := 'failed';
      note   := sqlerrm;
    end;

    return next;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_fix_purchase_double_credit_v2(p_company_ids uuid[], p_dry_run boolean DEFAULT true)
 RETURNS TABLE(company_id uuid, supplier_id uuid, gl_code text, needed numeric, already numeric, adjustment numeric, action text, note text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r       record;
  v_entry uuid;
  v_amt   numeric;
begin
  if p_company_ids is null or coalesce(array_length(p_company_ids, 1), 0) = 0 then
    raise exception 'لازم تحدد الشركات صريح — مفيش تصحيح على «كل الشركات»'
      using errcode = '22023';
  end if;

  -- مفتاح التسوية لازم يكون في السجل، وإلا قيدها مش هيظهر في `already`
  -- والتقرير هيقول «فيه فرق» بعد ما التنفيذ يخلص.
  if not (public.gl_purchase_correction_salt_current()
          = any (public.gl_purchase_correction_salts())) then
    raise exception 'مفتاح التسوية مش مسجّل في gl_purchase_correction_salts'
      using errcode = '22023';
  end if;

  if exists (
    select 1 from unnest(p_company_ids) c(id)
     where not public.is_company_member(c.id)
  ) then
    raise exception 'مفيش صلاحية على شركة من الشركات المطلوبة'
      using errcode = '42501';
  end if;

  for r in
    select * from public.gl_purchase_double_credit_report(p_company_ids) rep
     where rep.row_kind = 'supplier_total'
       and abs(coalesce(rep.adjustment, 0)) > 0.005
  loop
    company_id  := r.company_id;
    supplier_id := r.supplier_id;
    gl_code     := r.gl_code;
    needed      := r.needed;
    already     := r.already;
    adjustment  := r.adjustment;

    if p_dry_run then
      action := 'would_adjust';
      note   := null;
      return next;
      continue;
    end if;

    v_amt := r.adjustment;

    begin
      v_entry := public._gl_post_entry_core(
        r.company_id,
        now(),
        'cash_manual',
        md5(r.company_id::text || coalesce(r.supplier_id::text, '-') || r.gl_code
            || public.gl_purchase_correction_salt_current())::uuid,
        case when v_amt > 0
             then jsonb_build_array(
                    jsonb_build_object('account', r.gl_code, 'debit', v_amt, 'credit', 0,
                                       'memo', 'تسوية تصحيح خصم الشراء المزدوج'),
                    jsonb_build_object('account', '2201', 'debit', 0, 'credit', v_amt,
                                       'memo', 'تسوية تصحيح خصم الشراء المزدوج')
                      || public.gl_party('supplier', r.supplier_id))
             else jsonb_build_array(
                    jsonb_build_object('account', r.gl_code, 'debit', 0, 'credit', -v_amt,
                                       'memo', 'تسوية تصحيح خصم الشراء المزدوج'),
                    jsonb_build_object('account', '2201', 'debit', -v_amt, 'credit', 0,
                                       'memo', 'تسوية تصحيح خصم الشراء المزدوج')
                      || public.gl_party('supplier', r.supplier_id))
        end,
        'تسوية تصحيح خصم الشراء المزدوج',
        null
      );

      if v_entry is null then
        action := 'skipped';
        note   := 'مفيش قيد اتكوّن';
      else
        action := 'posted';
        note   := format('قيد %s', v_entry);
      end if;
    exception when others then
      action := 'failed';
      note   := sqlerrm;
    end;

    return next;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_guard_single_transfer_entry()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.source_type in ('custody_transfer', 'transfer')
     and coalesce(new.reversal_of, '00000000-0000-0000-0000-000000000000'::uuid)
         = '00000000-0000-0000-0000-000000000000'::uuid
     and new.source_id is not null
     and exists (
       select 1 from public.gl_journal_entries e
        where e.company_id = new.company_id
          and e.source_type = new.source_type
          and e.source_id = new.source_id
          and e.reversal_of is null
     )
  then
    raise exception 'فيه قيد شغّال بالفعل لنفس التحويل (%, %) — التحويل بيتسجل بقيد واحد بس',
      new.source_type, new.source_id
      using errcode = 'check_violation';
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_income_statement(p_company_id uuid, p_from date, p_to date)
 RETURNS TABLE(code text, name text, kind text, amount numeric)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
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
       and e.reversal_of is null
     and e.entry_date::date >= p_from
     and e.entry_date::date <= p_to
   group by a.id, a.code, a.name, a.kind
  having sum(case when a.kind = 'revenue'
                  then l.credit - l.debit
                  else l.debit - l.credit end) <> 0
   order by a.code;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_link_cash_accounts(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_link_drawer_opening(p_company_id uuid, p_cash_transaction_id uuid, p_as_of date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;

  return public._gl_link_drawer_opening_core(
    p_company_id, p_cash_transaction_id, p_as_of
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_opening_balances(p_company_id uuid)
 RETURNS TABLE(entry_id uuid, entry_date timestamp with time zone, entry_no bigint, debit_total numeric, credit_total numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.id,
         e.entry_date,
         e.entry_no,
         coalesce(sum(l.debit), 0),
         coalesce(sum(l.credit), 0)
    from public.gl_journal_entries e
    left join public.gl_journal_lines l on l.entry_id = e.id
   where e.id = public.gl_opening_entry_id(p_company_id)
   group by e.id, e.entry_date, e.entry_no;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_opening_entry_id(p_company_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id
    from public.gl_journal_entries
   where company_id = p_company_id
     and source_type = 'opening'
     and source_id = p_company_id
     and reversal_of is null
     and reversed_by is null
   limit 1;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_other_cash_lines(p_company_id uuid, p_cash_account_id uuid, p_direction text, p_amount numeric, p_counterpart_code text, p_memo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cash text;
begin
  if coalesce(p_amount, 0) <= 0 then
    return null;
  end if;

  v_cash := public.gl_cash_code_for_cash_account(p_company_id, p_cash_account_id);

  if p_direction = 'in' then
    return jsonb_build_array(
      jsonb_build_object('account', v_cash, 'debit', p_amount, 'credit', 0,
                         'memo', p_memo),
      jsonb_build_object('account', p_counterpart_code,
                         'debit', 0, 'credit', p_amount)
    );
  end if;

  return jsonb_build_array(
    jsonb_build_object('account', p_counterpart_code, 'debit', p_amount,
                       'credit', 0, 'memo', p_memo),
    jsonb_build_object('account', v_cash, 'debit', 0, 'credit', p_amount)
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_party(p_type text, p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
           when p_id is null then '{}'::jsonb
           else jsonb_build_object('party_type', p_type, 'party_id', p_id)
         end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_payroll_accrual_lines(p_salary employee_salaries)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(
    jsonb_build_object('account', '5301', 'debit', p_salary.net_amount, 'credit', 0)
      || public.gl_party('employee', p_salary.employee_id),
    jsonb_build_object('account', '2301', 'debit', 0, 'credit', p_salary.net_amount)
      || public.gl_party('employee', p_salary.employee_id)
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_advance_cash(p_cash_transaction_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_cash_transfer(p_cash_transaction_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row       public.cash_transactions%rowtype;
  v_pair      public.cash_transactions%rowtype;
  v_out       public.cash_transactions%rowtype;
  v_in        public.cash_transactions%rowtype;
  v_code_out  text;
  v_code_in   text;
  v_is_custody boolean;
  v_entry_type text;
  v_entry_key uuid;
  v_pair_type text;
begin
  select * into v_row from public.cash_transactions
   where id = p_cash_transaction_id;

  if v_row.id is null then
    return null;
  end if;
  if v_row.source_type not in ('transfer', 'custody_transfer_in', 'custody_transfer_out') then
    return null;
  end if;
  if coalesce(v_row.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_row.company_id) then
    return null;
  end if;

  v_is_custody := v_row.source_type in ('custody_transfer_in', 'custody_transfer_out');
  v_pair_type  := case when v_is_custody then v_row.source_type
                       else 'transfer' end;
  v_entry_type := case when v_is_custody then 'custody_transfer'
                       else 'transfer' end;

  -- الطرف التاني:
  --   تحويل عادي: نفس `source_id` (زي الأول بالحرف).
  --   تحويل عهدة: نفس `reference` (الرجلين بيتكتبوا بـv_ref واحد، والـid
  --   مختلف على كل رجل) — ومن غير reference بنرجع لـsource_id.
  if v_is_custody and v_row.reference is not null then
    select * into v_pair
      from public.cash_transactions ct
     where ct.company_id = v_row.company_id
       and ct.source_type in ('custody_transfer_in', 'custody_transfer_out')
       and ct.reference = v_row.reference
       and ct.direction <> v_row.direction
       and ct.id <> v_row.id
     order by abs(extract(epoch from (ct.transaction_date - v_row.transaction_date))),
              ct.id
     limit 1;
  elsif v_row.source_id is not null then
    select * into v_pair
      from public.cash_transactions ct
     where ct.company_id = v_row.company_id
       and ct.source_type = v_pair_type
       and ct.source_id = v_row.source_id
       and ct.direction <> v_row.direction
       and ct.id <> v_row.id
     order by abs(extract(epoch from (ct.transaction_date - v_row.transaction_date))),
              ct.id
     limit 1;
  end if;

  if v_pair.id is null then
    -- لسه ما اتكتبش (أو التحويل اتسجل بحركة واحدة). مش بنرحّل حاجة،
    -- والحركة بتظهر في gl_unpaired_cash_movements للمراجعة.
    return null;
  end if;

  v_out := case when v_row.direction = 'out' then v_row else v_pair end;
  v_in  := case when v_row.direction = 'in' then v_row else v_pair end;

  v_code_out := public.gl_cash_code_for_cash_account(v_row.company_id, v_out.account_id);
  v_code_in  := public.gl_cash_code_for_cash_account(v_row.company_id, v_in.account_id);

  if v_code_out = v_code_in then
    -- الخزنتين على نفس حساب الدفتر: مفيش أثر محاسبي، ومفيش قيد صفري.
    return null;
  end if;

  -- مفتاح القيد: id رجل الـout. نداء الـtrigger من أي رجل بيحسب نفس المفتاح،
  -- فالحماية من التكرار بتخلي القيد واحد.
  v_entry_key := case when v_is_custody then v_out.id
                      else coalesce(v_row.source_id, v_out.id) end;

  return public._gl_post_entry_core(
    v_row.company_id,
    coalesce(v_in.transaction_date, v_row.transaction_date, now()),
    v_entry_type,
    v_entry_key,
    jsonb_build_array(
      jsonb_build_object('account', v_code_in, 'debit', v_in.amount, 'credit', 0,
                         'memo', case when v_is_custody then 'عهدة واردة' else 'تحويل وارد' end),
      jsonb_build_object('account', v_code_out, 'debit', 0, 'credit', v_out.amount,
                         'memo', case when v_is_custody then 'عهدة صادرة' else 'تحويل صادر' end)
    ),
    case when v_is_custody
         then 'تحويل عهدة: ' else 'تحويل بين خزنتين: ' end
      || coalesce(v_row.reference, ''),
    null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_customer_payment(p_payment_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_entry(p_company_id uuid, p_entry_date timestamp with time zone, p_source_type text, p_source_id uuid, p_lines jsonb, p_memo text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  return public._gl_post_entry_core(
    p_company_id, p_entry_date, p_source_type, p_source_id, p_lines, p_memo, null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_expense(p_expense_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_manual_entry(p_company_id uuid, p_entry_date timestamp with time zone, p_memo text, p_lines jsonb, p_client_uuid uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;
  if p_client_uuid is null then
    raise exception 'A manual entry needs a client uuid' using errcode = '22023';
  end if;
  return public._gl_post_entry_core(
    p_company_id, p_entry_date, 'manual', p_client_uuid, p_lines, p_memo, null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_opening_balances(p_company_id uuid, p_lines jsonb, p_as_of date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_existing uuid;
  v_date     date;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_existing := public.gl_opening_entry_id(p_company_id);
  if v_existing is not null then
    return v_existing;
  end if;

  v_date := coalesce(p_as_of, public.gl_fiscal_year_start(p_company_id, current_date));

  -- Noon, so the entry cannot fall on the day before in another timezone.
  return public._gl_post_entry_core(
    p_company_id,
    (v_date::timestamp + interval '12 hours') at time zone 'UTC',
    'opening',
    p_company_id,
    p_lines,
    'أرصدة افتتاحية ' || to_char(v_date, 'YYYY-MM-DD'),
    null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_other_cash(p_cash_transaction_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row         public.cash_transactions%rowtype;
  v_counterpart text;
  v_source_type text;
  v_memo        text;
begin
  select * into v_row from public.cash_transactions
   where id = p_cash_transaction_id;
  if v_row.id is null then
    return null;
  end if;
  if coalesce(v_row.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_row.company_id) then
    return null;
  end if;

  case v_row.source_type
    when 'manual' then
      -- الطرف المقابل: اللي الشاشة بعتته، وإلا 1299 زي قبل كده بالحرف.
      -- coalesce + nullif + btrim بتغطي الحالات التلاتة: NULL، سلسلة فاضية،
      -- ومسافات بس.
      v_counterpart := coalesce(
        nullif(btrim(coalesce(v_row.counterpart_code, '')), ''),
        '1299'
      );
      v_source_type := 'cash_manual';
      v_memo := 'حركة خزنة يدوية';
    else
      -- الأنواع دي ليها مسار ترحيل تاني، فمش خطأ إنها توصل هنا:
      --   transfer / custody_transfer_*  → gl_post_cash_transfer
      --   advance                        → gl_post_advance_cash
      --   opening                        → قيد الأرصدة الافتتاحية للشركة
      --   sale / purchase / …            → الترحيل من المستند نفسه
      if v_row.source_type in (
           'transfer', 'custody_transfer_in', 'custody_transfer_out',
           'advance', 'opening',
           'sale', 'sale_return', 'purchase', 'purchase_return',
           'supplier_payment', 'supplier_refund',
           'customer_payment', 'customer_refund',
           'expense', 'salary'
         ) then
        return null;
      end if;

      -- نوع مش معروف: مش هيترحّل في أي مكان. بنسجّله بدل ما يختفي.
      perform public.gl_record_error(
        v_row.company_id,
        coalesce(v_row.source_type, '(null)'),
        v_row.id,
        format('نوع حركة نقدية من غير مسار ترحيل: % (مبلغ %s · حساب %s)',
               coalesce(v_row.source_type, '(null)'), v_row.amount, v_row.account_id)
      );
      return null;
  end case;

  perform public.gl_ensure_cash_movement_accounts(v_row.company_id);

  return public._gl_post_entry_core(
    v_row.company_id,
    coalesce(v_row.transaction_date, now()),
    v_source_type,
    v_row.id,
    public.gl_other_cash_lines(
      v_row.company_id, v_row.account_id, coalesce(v_row.direction, 'out'),
      v_row.amount, v_counterpart,
      coalesce(v_row.reference, v_row.notes, v_memo)
    ),
    v_memo || ': ' || coalesce(v_row.reference, v_row.notes, ''),
    null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_payroll_accrual(p_salary_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_purchase(p_purchase_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_purchase_return(p_return_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    (v_return.return_date::timestamp) at time zone 'UTC',
    'purchase_return',
    v_return.id, public.gl_purchase_return_lines(v_return),
    'مرتجع شراء ' || coalesce(v_return.return_number, left(v_return.id::text, 8)),
    null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_salary(p_salary_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_salary_advance_offset(p_salary_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_salary public.employee_salaries%rowtype;
  v_lines  jsonb;
begin
  select * into v_salary from public.employee_salaries where id = p_salary_id;
  if v_salary.id is null or v_salary.paid_at is null then
    return null;
  end if;

  v_lines := public.gl_salary_advance_offset_lines(v_salary);
  if v_lines is null then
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
    v_lines,
    'خصم سلفة من راتب ' || to_char(v_salary.salary_month, 'YYYY-MM'),
    null
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_sale(p_sale_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_sale_return(p_return_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_post_supplier_payment(p_payment_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_purchase_correction_salt_current()
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select 'purchase-double-fix-v2-20261215'::text;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_purchase_correction_salts()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array[
    'purchase-double-fix-20261215',      -- 149: الدفعة الأولى (اللي زوّدت)
    'purchase-double-fix-v2-20261215'    -- 152: تسوية الفرق فاتورة بفاتورة
  ]::text[];
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_purchase_double_credit_report(p_company_ids uuid[])
 RETURNS TABLE(row_kind text, company_id uuid, supplier_id uuid, invoice_id uuid, invoice_number text, paid_amount numeric, has_purchase_cash boolean, gl_code text, gl_cash_credit numeric, needed numeric, already numeric, adjustment numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  g record;
  v_already numeric;
  v_needed  numeric;
  v_has_code boolean;
begin
  if p_company_ids is null or coalesce(array_length(p_company_ids, 1), 0) = 0 then
    raise exception 'لازم تحدد الشركات صريح' using errcode = '22023';
  end if;

  -- (أ) صف لكل فاتورة ولكل كود نقد في قيدها.
  for g in
    select p.id as purchase_id,
           p.company_id,
           p.supplier_id,
           p.invoice_number,
           coalesce(p.paid_amount, 0) as paid_amount,
           a.code as gl_code,
           sum(l.credit) as gl_credit,
           exists (
             select 1 from public.cash_transactions ct
              where ct.company_id = p.company_id
                and ct.source_type = 'purchase'
                and ct.source_id = p.id
           ) as has_purchase_cash
      from public.purchases p
      join public.gl_journal_entries e
        on e.company_id = p.company_id
       and e.source_type = 'purchase'
       and e.source_id = p.id
       and e.reversal_of is null
      join public.gl_journal_lines l
        on l.entry_id = e.id
       and l.credit > 0
      join public.gl_accounts a
        on a.id = l.account_id
       and a.code in ('1101', '1102', '1203')
     where p.company_id = any (p_company_ids)
       and p.status <> 'cancelled'
     group by p.id, p.company_id, p.supplier_id, p.invoice_number, p.paid_amount, a.code
     order by p.invoice_number, a.code
  loop
    row_kind          := 'invoice';
    company_id        := g.company_id;
    supplier_id       := g.supplier_id;
    invoice_id        := g.purchase_id;
    invoice_number    := g.invoice_number;
    paid_amount       := round(g.paid_amount, 2);
    has_purchase_cash := g.has_purchase_cash;
    gl_code           := g.gl_code;
    gl_cash_credit    := round(g.gl_credit, 2);
    needed            := case when g.has_purchase_cash then 0 else round(g.gl_credit, 2) end;
    already           := null;
    adjustment        := null;
    return next;
  end loop;

  -- (ب) إجمالي لكل (شركة · مورد · كود): المطلوب مقابل اللي `149` عملته.
  for g in
    select p.company_id,
           p.supplier_id,
           a.code as gl_code,
           sum(case
                 when exists (
                   select 1 from public.cash_transactions ct
                    where ct.company_id = p.company_id
                      and ct.source_type = 'purchase'
                      and ct.source_id = p.id)
                 then 0
                 else l.credit
               end) as needed
      from public.purchases p
      join public.gl_journal_entries e
        on e.company_id = p.company_id
       and e.source_type = 'purchase'
       and e.source_id = p.id
       and e.reversal_of is null
      join public.gl_journal_lines l
        on l.entry_id = e.id
       and l.credit > 0
      join public.gl_accounts a
        on a.id = l.account_id
       and a.code in ('1101', '1102', '1203')
     where p.company_id = any (p_company_ids)
       and p.status <> 'cancelled'
     group by p.company_id, p.supplier_id, a.code
  loop
    v_needed := round(coalesce(g.needed, 0), 2);

    -- اللي اتصحح فعلًا: **صافي** الأثر على كود الخزنة عبر كل مفاتيح
    -- التصحيح المسجّلة. مدين − دائن، لأن قيد `149` بيدين الخزنة وقيد التسوية
    -- بيدائنها لما `149` تكون زوّدت. جمع المدين لوحده بيسيب فرق وهمي للأبد.
    select coalesce(sum(l.debit - l.credit), 0)
      into v_already
      from public.gl_journal_entries e
      join public.gl_journal_lines l on l.entry_id = e.id
      join public.gl_accounts a on a.id = l.account_id
     where e.company_id = g.company_id
       and e.source_type = 'cash_manual'
       and e.reversal_of is null
       and e.status <> 'reversed'
       and a.code = g.gl_code
       and e.source_id in (
             select md5(g.company_id::text || coalesce(g.supplier_id::text, '-')
                        || g.gl_code || s)::uuid
               from unnest(public.gl_purchase_correction_salts()) s);

    row_kind          := 'supplier_total';
    company_id        := g.company_id;
    supplier_id       := g.supplier_id;
    invoice_id        := null;
    invoice_number    := null;
    paid_amount       := null;
    has_purchase_cash := null;
    gl_code           := g.gl_code;
    gl_cash_credit    := null;
    needed            := v_needed;
    already           := round(coalesce(v_already, 0), 2);
    adjustment        := round(v_needed - coalesce(v_already, 0), 2);
    return next;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_purchase_lines(p_purchase purchases)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines    jsonb := '[]'::jsonb;
  v_paid     numeric(15,4) := coalesce(p_purchase.paid_amount, 0);
  v_direct   numeric(15,4) := 0;
  v_net      numeric(15,4);
  v_owed     numeric(15,4);
  v_cash     text;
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

  -- المدفوع «نقدًا وقت الإنشاء» بس. لو فيه صف دفعة مورد، الفلوس خرجت من قيد
  -- الدفعة، وخصمها هنا تاني بيدائن الخزنة مرتين.
  if v_paid > 0 and not exists (
       select 1 from public.supplier_payments sp
        where sp.purchase_id = p_purchase.id
     ) then
    v_direct := v_paid;
  end if;

  if v_direct > 0 then
    -- كود الحساب من الحركة النقدية اللي اتكتبت فعلاً، ومش من طريقة الدفع.
    v_cash := coalesce(
      (select public.gl_cash_code_for_cash_account(p_purchase.company_id, ct.account_id)
         from public.cash_transactions ct
        where ct.company_id = p_purchase.company_id
          and ct.source_type = 'purchase'
          and ct.source_id = p_purchase.id
        order by ct.created_at
        limit 1),
      public.gl_cash_code_for_method(p_purchase.company_id, p_purchase.payment_method)
    );
    v_lines := v_lines || jsonb_build_object(
      'account', v_cash, 'debit', 0, 'credit', v_direct
    );
  end if;

  v_owed := coalesce(p_purchase.total, 0) - v_direct;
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_purchase_return_lines(p_return purchase_returns)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_ready(p_company_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.gl_accounts where company_id = p_company_id
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_record_error(p_company_id uuid, p_source_type text, p_source_id uuid, p_message text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.gl_posting_errors
    (company_id, source_type, source_id, message)
  values (p_company_id, p_source_type, p_source_id, left(coalesce(p_message, '?'), 800));
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_register_orphan_cash(p_company_ids uuid[], p_dry_run boolean DEFAULT true)
 RETURNS TABLE(movement_id uuid, company_id uuid, source_type text, direction text, amount numeric, movement_date timestamp with time zone, reason text, action text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
begin
  if p_company_ids is null or coalesce(array_length(p_company_ids, 1), 0) = 0 then
    raise exception 'لازم تحدد الشركات صريح'
      using errcode = '22023';
  end if;

  if exists (
    select 1 from unnest(p_company_ids) c(id)
     where not public.is_company_member(c.id)
  ) then
    raise exception 'مفيش صلاحية على شركة من الشركات المطلوبة'
      using errcode = '42501';
  end if;

  for r in
    select ct.id, ct.company_id, ct.source_type, ct.direction, ct.amount,
           ct.transaction_date, ct.source_id
      from public.cash_transactions ct
     where ct.company_id = any (p_company_ids)
       and coalesce(ct.amount, 0) > 0
       -- اليتيمة: حركة مرتبطة بمستند، والمستند مش موجود (أو مش محدد أصلًا).
       -- أي نوع مش مستندي (manual/opening/transfer/custody_transfer_*) مابيتلمسش.
       and case ct.source_type
             when 'sale' then
               ct.source_id is null
               or not exists (select 1 from public.sales s where s.id = ct.source_id)
             when 'sale_return' then
               ct.source_id is null
               or not exists (select 1 from public.sale_returns s where s.id = ct.source_id)
             when 'purchase' then
               ct.source_id is null
               or not exists (select 1 from public.purchases s where s.id = ct.source_id)
             when 'purchase_return' then
               ct.source_id is null
               or not exists (select 1 from public.purchase_returns s where s.id = ct.source_id)
             when 'customer_payment' then
               ct.source_id is null
               or not exists (select 1 from public.customer_payments s where s.id = ct.source_id)
             when 'supplier_payment' then
               ct.source_id is null
               or not exists (select 1 from public.supplier_payments s where s.id = ct.source_id)
             when 'expense' then
               ct.source_id is null
               or not exists (select 1 from public.expenses s where s.id = ct.source_id)
             when 'salary' then
               ct.source_id is null
               or not exists (select 1 from public.employee_salaries s where s.id = ct.source_id)
             else false
           end
       -- متسجّلة قبل كده؟ ما نكرّرهاش.
       and not exists (
         select 1 from public.gl_posting_errors g
          where g.company_id = ct.company_id
            and g.source_id = ct.id
       )
     order by ct.company_id, ct.transaction_date, ct.id
  loop
    movement_id   := r.id;
    company_id    := r.company_id;
    source_type   := r.source_type;
    direction     := r.direction;
    amount        := r.amount;
    movement_date := r.transaction_date;
    reason        := case when r.source_id is null
                          then 'حركة نقدية بلا مستند (source_id = NULL) — يتيمة'
                          else format('حركة نقدية مستندها (%s) مش موجود — يتيمة', r.source_id)
                     end;

    if p_dry_run then
      action := 'would_register';
    else
      perform public.gl_record_error(
        r.company_id, coalesce(r.source_type, '(null)'), r.id, reason
      );
      action := 'registered';
    end if;

    return next;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_replace_source_entry(p_company_id uuid, p_source_type text, p_source_id uuid, p_lines jsonb, p_memo text, p_entry_date timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_repost_unposted_cash(p_company_id uuid, p_dry_run boolean DEFAULT true)
 RETURNS TABLE(movement_id uuid, source_type text, direction text, amount numeric, gl_code text, action text, note text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r        record;
  v_entry  uuid;
  v_action text;
  v_note   text;
  v_codes  int;
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.view')) then
    raise exception 'Permission denied: % needs membership and accounting.view',
      p_company_id using errcode = '42501';
  end if;

  if not public.gl_ready(p_company_id) then
    raise exception 'الشركة % من غير شجرة حسابات — مفيش ترحيل ممكن', p_company_id;
  end if;

  for r in
    select ct.id, ct.source_type, ct.direction, ct.amount, ct.account_id,
           ct.source_id, ct.reference
      from public.cash_transactions ct
     where ct.company_id = p_company_id
       and coalesce(ct.amount, 0) > 0
       and not public.gl_cash_movement_has_entry(ct.id)
     order by ct.transaction_date, ct.id
  loop
    movement_id := r.id;
    source_type := r.source_type;
    direction   := r.direction;
    amount      := r.amount;
    gl_code     := public.gl_cash_code_for_cash_account(p_company_id, r.account_id);

    if r.source_type in (
         'sale', 'sale_return', 'purchase', 'purchase_return',
         'customer_payment', 'customer_refund',
         'supplier_payment', 'supplier_refund',
         'expense', 'salary'
       ) then
      action := 'document_linked';
      note   := format('الترحيل بيتم من المستند (%s) — استخدم gl_retry_posting على source_id %s',
                       r.source_type, r.source_id);
      return next;
      continue;
    end if;

    if r.source_type = 'opening' then
      action := 'company_opening';
      note   := case when exists (
                       select 1 from public.gl_journal_entries e
                        where e.company_id = p_company_id
                          and e.source_type = 'opening'
                          and e.source_id = p_company_id
                          and e.reversal_of is null
                     )
                     then 'الشركة عندها قيد أرصدة افتتاحية — الحركة دي متغطّاة بالقيد'
                     else 'الشركة من غير قيد أرصدة افتتاحية — الربط من شاشة الأرصدة الافتتاحية (gl_link_drawer_opening)'
                end;
      return next;
      continue;
    end if;

    if r.source_type not in ('manual', 'advance', 'transfer',
                             'custody_transfer_in', 'custody_transfer_out') then
      action := 'unknown_type';
      note   := 'نوع من غير مسار ترحيل — بيتسجّل في gl_posting_errors';
      if not p_dry_run then
        perform public.gl_post_other_cash(r.id);
      end if;
      return next;
      continue;
    end if;

    -- تحويل طرفيه على نفس كود الحساب: مفيش أثر محاسبي، ومفيش قيد صفري.
    -- لازم يتسجّل `skipped` بسببه مش `posted`.
    if r.source_type in ('transfer', 'custody_transfer_in', 'custody_transfer_out') then
      select count(distinct public.gl_cash_code_for_cash_account(p_company_id, ct2.account_id))
        into v_codes
        from public.cash_transactions ct2
       where ct2.company_id = p_company_id
         and ct2.source_type in ('transfer', 'custody_transfer_in', 'custody_transfer_out')
         and (
           (ct2.source_id is not null and ct2.source_id = r.source_id)
           or (ct2.reference is not null and ct2.reference = r.reference)
         );

      if coalesce(v_codes, 0) <= 1 then
        action := 'skipped';
        note   := 'الطرفين على نفس كود الحساب — مفيش أثر محاسبي يستاهل قيد';
        return next;
        continue;
      end if;
    end if;

    if p_dry_run then
      action := 'would_post';
      note   := null;
      return next;
      continue;
    end if;

    begin
      v_entry := public.gl_retry_posting(p_company_id, r.source_type, r.id);
      if v_entry is null then
        action := 'skipped';
        note   := 'مفيش قيد اتكوّن — الطرف التاني لسه ما اتكتبش أو الحركة صفرية';
      else
        action := 'posted';
        note   := format('قيد %s', v_entry);
      end if;
    exception when others then
      action := 'failed';
      note   := sqlerrm;
    end;

    return next;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_retry_posting(p_company_id uuid, p_source_type text, p_source_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_entry uuid;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  if p_source_id is null then
    raise exception 'A retry needs the document id' using errcode = '22023';
  end if;

  case p_source_type
    when 'sale' then
      v_entry := public.gl_post_sale(p_source_id);
    when 'sale_return' then
      v_entry := public.gl_post_sale_return(p_source_id);
    when 'purchase' then
      v_entry := public.gl_post_purchase(p_source_id);
    when 'purchase_return' then
      v_entry := public.gl_post_purchase_return(p_source_id);
    when 'expense' then
      v_entry := public.gl_post_expense(p_source_id);
    when 'customer_payment' then
      v_entry := public.gl_post_customer_payment(p_source_id);
    when 'supplier_payment' then
      v_entry := public.gl_post_supplier_payment(p_source_id);
    when 'payroll' then
      v_entry := public.gl_post_payroll_accrual(p_source_id);
      if v_entry is null and public.gl_post_salary(p_source_id) is not null then
        select id into v_entry
          from public.gl_journal_entries
         where company_id = p_company_id
           and source_type = 'payroll_payment'
           and source_id = p_source_id
           and reversal_of is null
         limit 1;
      end if;
    when 'payroll_payment' then
      v_entry := public.gl_post_salary(p_source_id);
    -- الحركات النقدية: `p_source_id` هو `cash_transactions.id`.
    when 'manual' then
      v_entry := public.gl_post_other_cash(p_source_id);
    when 'advance' then
      v_entry := public.gl_post_advance_cash(p_source_id);
    when 'transfer', 'custody_transfer_in', 'custody_transfer_out' then
      v_entry := public.gl_post_cash_transfer(p_source_id);
    else
      raise exception 'Unknown document type %', p_source_type
        using errcode = '22023';
  end case;

  if v_entry is null then
    select id into v_entry
      from public.gl_journal_entries
     where company_id = p_company_id
       and source_id = p_source_id
       and reversal_of is null
     order by entry_no
     limit 1;
  end if;

  if v_entry is null and not public.gl_document_has_value(p_source_type, p_source_id) then
    delete from public.gl_posting_errors
     where company_id = p_company_id and source_id = p_source_id;
    return null;
  end if;

  if v_entry is null then
    raise exception 'The document still cannot be posted; the reason is unchanged.'
      using errcode = '23514';
  end if;

  delete from public.gl_posting_errors
   where company_id = p_company_id
     and source_id = p_source_id
     and source_type in (p_source_type, 'payroll', 'payroll_payment');

  return v_entry;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_reverse_entry(p_entry_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_entry  public.gl_journal_entries%rowtype;
  v_lines  jsonb;
  v_new_id uuid;
begin
  select * into v_entry from public.gl_journal_entries where id = p_entry_id;
  if v_entry.id is null then
    raise exception 'Journal entry % does not exist', p_entry_id using errcode = '23503';
  end if;
  if not (public.is_company_member(v_entry.company_id)
          and public.has_permission(v_entry.company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage',
      v_entry.company_id using errcode = '42501';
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_reverse_source(p_company_id uuid, p_source_type text, p_source_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_entry_id uuid;
begin
  v_entry_id := public.gl_active_entry_id(p_company_id, p_source_type, p_source_id);
  if v_entry_id is null then
    return null;
  end if;
  return public.gl_reverse_entry(v_entry_id);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_salary_advance_offset_lines(p_salary employee_salaries)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_amount numeric(15, 4);
begin
  v_amount := coalesce(p_salary.advances_deducted, 0);
  if v_amount <= 0 then
    return null;
  end if;

  return jsonb_build_array(
    jsonb_build_object('account', '5301', 'debit', v_amount, 'credit', 0,
                       'memo', 'سلفة مخصومة من الراتب')
      || public.gl_party('employee', p_salary.employee_id),
    jsonb_build_object('account', '1202', 'debit', 0, 'credit', v_amount)
      || public.gl_party('employee', p_salary.employee_id)
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_salary_has_accrual(p_salary_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.gl_journal_entries e
      join public.gl_journal_lines l on l.entry_id = e.id
      join public.gl_accounts a on a.id = l.account_id
     where e.source_type = 'payroll'
       and e.source_id = p_salary_id
       and e.reversal_of is null
       and e.reversed_by is null
       and a.code = '2301'
       and l.credit > 0
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_salary_lines(p_salary employee_salaries)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(
    jsonb_build_object('account', '5301', 'debit', p_salary.net_amount, 'credit', 0)
      || public.gl_party('employee', p_salary.employee_id),
    jsonb_build_object('account',
      public.gl_cash_code_for_method(p_salary.company_id, p_salary.payment_method),
      'debit', 0, 'credit', p_salary.net_amount)
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_sale_lines(p_sale sales)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines     jsonb := '[]'::jsonb;
  v_pay       record;
  v_collected numeric(15,4) := 0;
  v_owed      numeric(15,4);
  v_cogs      numeric(15,4) := 0;
begin
  for v_pay in
    select case when x.account_id is not null
                then public.gl_cash_code_for_cash_account(p_sale.company_id, x.account_id)
                else public.gl_cash_code_for_method(p_sale.company_id, x.payment_method)
           end as code,
           sum(x.amount) as amount
      from (
        select sp.payment_method,
               sp.amount,
               -- `cash_transactions.sale_payment_id` هو الربط المباشر بين
               -- صف الدفعة والحركة النقدية. (مفيش `source_type='sale_payment'`
               -- في القاعدة: حركة البيع بتتسجل `source_type='sale'` و
               -- `source_id` = الفاتورة، فالربط الصح بالعمود ده.)
               (select ct.account_id
                  from public.cash_transactions ct
                 where ct.sale_payment_id = sp.id
                 order by ct.created_at
                 limit 1) as account_id
          from public.sale_payments sp
         where sp.sale_id = p_sale.id
           and sp.amount > 0
      ) x
     group by 1
  loop
    v_collected := v_collected + v_pay.amount;
    v_lines := v_lines || jsonb_build_object(
      'account', v_pay.code,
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_sale_return_lines(p_return sale_returns)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_seed_default_chart(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  return public._gl_seed_chart_core(p_company_id);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_seed_extra_accounts(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_set_fiscal_year(p_company_id uuid, p_month integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'settings.company')) then
    raise exception 'Permission denied: % needs membership and settings.company', p_company_id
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_supplier_payment_lines(p_payment supplier_payments)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(
    jsonb_build_object('account', '2201', 'debit', p_payment.amount, 'credit', 0)
      || public.gl_party('supplier', p_payment.supplier_id),
    jsonb_build_object('account',
      public.gl_cash_code_for_method(p_payment.company_id, p_payment.payment_method),
      'debit', 0, 'credit', p_payment.amount)
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trial_balance(p_company_id uuid, p_from date, p_to date)
 RETURNS TABLE(code text, name text, kind text, normal_side text, opening_debit numeric, opening_credit numeric, period_debit numeric, period_credit numeric, closing_debit numeric, closing_credit numeric)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with lines as (
    select l.account_id,
           e.entry_date::date as entry_date,
           l.debit,
           l.credit
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and e.status = 'posted'
       and e.reversal_of is null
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_cash_advance()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_cash_other()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  begin
    if new.source_type in ('transfer', 'custody_transfer_in', 'custody_transfer_out') then
      perform public.gl_post_cash_transfer(new.id);
    else
      perform public.gl_post_other_cash(new.id);
    end if;
  exception when others then
    perform public.gl_record_error(new.company_id, new.source_type, new.id, sqlerrm);
  end;
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_customer_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  begin
    perform public.gl_post_customer_payment(new.id);
  exception when others then
    perform public.gl_record_error(new.company_id, 'customer_payment', new.id, sqlerrm);
  end;
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_expense()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_purchase()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_purchase_return()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_posted   boolean;
  v_is_new   boolean := tg_op = 'INSERT';
  v_post_now boolean;
begin
  begin
    -- القرار من حالة الصف نفسه، مش من إعداد جلسة: أي مستخدم authenticated
    -- يقدر يظبط إعداد جلسة، فما ينفعش يبقى الإعداد حارس للترحيل.
    select exists (
      select 1
        from public.gl_journal_entries je
       where je.company_id = new.company_id
         and je.source_type = 'purchase_return'
         and je.source_id = new.id
         and je.reversal_of is null
         and je.reversed_by is null
    ) into v_posted;

    if v_is_new then
      -- الإدخال: بس لو الرأس داخل جاهز (confirmed بإجمالي موجب).
      v_post_now := new.status = 'confirmed' and coalesce(new.total, 0) > 0;
    else
      -- التحديث: لازم يكون انتقال فعلي، مش مجرد تعديل على صف مؤكد قديم.
      v_post_now := new.status = 'confirmed'
                    and coalesce(new.total, 0) > 0
                    and (
                      old.status is distinct from 'confirmed'
                      or (coalesce(old.total, 0) <= 0 and new.total > 0)
                    );
    end if;

    if v_post_now and not v_posted then
      perform public.gl_post_purchase_return(new.id);

    elsif not v_is_new
          and new.status = 'cancelled'
          and old.status is distinct from 'cancelled'
          and v_posted then
      -- عكس القيد بيسيب القيد الأصلي، فشرط الانتقال هو اللي بيمنع العكس
      -- المكرر لو الصف الملغي اتحدّث تاني.
      perform public.gl_reverse_source(new.company_id, 'purchase_return', new.id);
    end if;

  exception when others then
    perform public.gl_record_error(new.company_id, 'purchase_return', new.id, sqlerrm);
  end;
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_salary()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_salary_advance_offset()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines jsonb;
begin
  begin
    if new.paid_at is null then
      return null;
    end if;

    -- INSERT مفيهوش old أصلًا، فبنفصله بدل ما نعتمد على تقييم مختصر.
    if tg_op = 'INSERT' then
      perform public.gl_post_salary_advance_offset(new.id);
      return null;
    end if;

    if old.paid_at is null then
      -- أول مرة الراتب يتدفع.
      perform public.gl_post_salary_advance_offset(new.id);
      return null;
    end if;

    if coalesce(old.advances_deducted, 0) = coalesce(new.advances_deducted, 0) then
      return null;
    end if;

    -- اتعدّل بعد الدفع: نستبدل القيد، أو نعكسه لو الخصم بقى صفر.
    v_lines := public.gl_salary_advance_offset_lines(new);
    if v_lines is null then
      perform public.gl_reverse_source(
        new.company_id, 'payroll_advance_offset', new.id);
    else
      perform public.gl_ensure_advance_account(new.company_id);
      perform public.gl_replace_source_entry(
        new.company_id,
        'payroll_advance_offset',
        new.id,
        v_lines,
        'خصم سلفة من راتب ' || to_char(new.salary_month, 'YYYY-MM'),
        new.paid_at
      );
    end if;
  exception when others then
    perform public.gl_record_error(
      new.company_id, 'payroll_advance_offset', new.id, sqlerrm);
  end;
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_sale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_sale_return()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_stock_cost()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_trigger_supplier_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  begin
    perform public.gl_post_supplier_payment(new.id);
  exception when others then
    perform public.gl_record_error(new.company_id, 'supplier_payment', new.id, sqlerrm);
  end;
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_unclassified_cash_balance(p_company_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(l.debit - l.credit), 0)
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where a.company_id = p_company_id
     and a.code = '1299'
     and e.status = 'posted';
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_unposted_cash_movements(p_company_id uuid)
 RETURNS TABLE(source_type text, movements bigint, amount numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with movements as (
    select ct.id,
           ct.source_id,
           ct.source_type,
           ct.amount,
           -- الدفتر بيسمّي نفس الحركة باسم تاني: الحركة اليدوية بتترحّل
           -- كـcash_manual، والعهد كـcustody_transfer، والراتب كـpayroll.
           -- من غير المطابقة دي كل حركة يدوية كانت تطلع «بلا قيد» غلط.
           case ct.source_type
             when 'manual' then 'cash_manual'
             when 'custody_transfer_in' then 'custody_transfer'
             when 'custody_transfer_out' then 'custody_transfer'
             when 'salary' then 'payroll'
             else ct.source_type
           end as gl_source_type
      from public.cash_transactions ct
     where ct.company_id = p_company_id
  )
  select m.source_type,
         count(*)       as movements,
         sum(m.amount)  as amount
    from movements m
   where not exists (
     select 1
       from public.gl_journal_entries e
      where e.company_id = p_company_id
        and e.status = 'posted'
        -- القيود بتخزّن رقم المستند مش رقم حركة الخزنة دايمًا، فبنقبل
        -- الاتنين: مصدر المستند ورقم الحركة نفسه.
        and e.source_id in (m.source_id, m.id)
        and (
          e.source_type = m.gl_source_type
          -- الراتب بيتحول لـpayroll أو payroll_payment حسب المسار.
          or (m.source_type = 'salary'
              and e.source_type in ('payroll', 'payroll_payment'))
          -- قيد الأرصدة الافتتاحية مربوط بالشركة نفسها مش بصف الخزنة،
          -- فبنطابقه بوجود قيد opening مرحّل للشركة.
          or (m.source_type = 'opening' and e.source_type = 'opening')
        )
   )
   group by m.source_type
   order by 2 desc;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.gl_update_account(p_account_id uuid, p_name text, p_is_active boolean, p_parent_code text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_account public.gl_accounts%rowtype;
  v_parent  uuid;
begin
  select * into v_account from public.gl_accounts where id = p_account_id;
  if v_account.id is null then
    raise exception 'Account % does not exist', p_account_id using errcode = '23503';
  end if;
  if not (public.is_company_member(v_account.company_id)
          and public.has_permission(v_account.company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage',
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
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_company_member_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Migrations, service role and SQL editor run without a user session.
  if auth.uid() is null then
    return new;
  end if;

  if public.is_platform_admin() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.role = 'owner' then
      -- Bootstrap: the first member of a brand-new company (signup flow).
      if not exists (
        select 1 from public.company_members cm
         where cm.company_id = new.company_id
      ) then
        return new;
      end if;

      if not public.has_company_role(new.company_id, array['owner']) then
        raise exception 'Only an owner can grant the owner role'
          using errcode = 'insufficient_privilege';
      end if;
    end if;
    return new;
  end if;

  -- UPDATE: moving a member to or from the owner role requires an owner.
  if new.role is distinct from old.role
     and (new.role = 'owner' or old.role = 'owner')
     and not public.has_company_role(new.company_id, array['owner']) then
    raise exception 'Only an owner can change the owner role'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_company_subscription_columns()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Direct DB access (migrations / service_role / SQL editor): allow.
  if auth.uid() is null then
    return new;
  end if;

  -- Platform admins may change anything on companies.
  if public.is_platform_admin() then
    return new;
  end if;

  -- Active platform staff with the subscriptions permission may too: renewals
  -- are made from the admin panel, not from the owner's app.
  if exists (
       select 1 from public.admin_staff s
        where s.user_id = auth.uid() and s.is_active
     )
     and public.admin_has_permission('subscriptions.write') then
    return new;
  end if;

  -- Guard the *actual* subscription columns on public.companies.
  if new.plan_id                 is distinct from old.plan_id
     or new.subscription_status     is distinct from old.subscription_status
     or new.subscription_started_at is distinct from old.subscription_started_at
     or new.trial_ends_at           is distinct from old.trial_ends_at
     or new.billing_cycle           is distinct from old.billing_cycle
     or new.subscribed_until        is distinct from old.subscribed_until
  then
    raise exception
      'Subscription fields can only be changed by a platform admin'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_demo_account()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if old.email = 'demo@hesaby.app'
     and new.encrypted_password is distinct from old.encrypted_password
     and coalesce(current_setting('hesaby.demo_seed', true), 'off') <> 'on'
  then
    raise exception 'حساب الديمو مشترك، ومينفعش تغيير كلمة مروره من التطبيق';
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_last_active_owner()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_company_id        uuid;
  v_remaining_owners  int;
begin
  -- Only an active owner row can trigger the guard.
  if old.role <> 'owner' or old.is_active = false then
    return coalesce(new, old);
  end if;

  -- UPDATE that leaves the row as an active owner in the same company
  -- cannot orphan the company.
  if tg_op = 'UPDATE'
     and new.role = 'owner'
     and new.is_active = true
     and new.company_id = old.company_id then
    return new;
  end if;

  v_company_id := old.company_id;

  -- Serialise concurrent operations affecting this company's members.
  perform 1
    from public.companies
   where id = v_company_id
     for update;

  select count(*) into v_remaining_owners
    from public.company_members
   where company_id = v_company_id
     and role       = 'owner'
     and is_active  = true
     and id        <> old.id;

  if v_remaining_owners = 0 then
    raise exception
      'Cannot remove or demote the last active owner of company %',
      v_company_id
      using errcode = 'check_violation';
  end if;

  return coalesce(new, old);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_owner_permissions()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.role = 'owner'
     and cardinality(new.denied_permissions) > 0 then
    raise exception
      'Cannot revoke permissions from an owner'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_plan_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company uuid;
  v_kind    text;
  v_limit   integer;
  v_usage   integer;
  v_exists  boolean := false;
begin
  if auth.uid() is null then
    return new;
  end if;
  if public.is_platform_admin() then
    return new;
  end if;
  if tg_table_name = 'company_members' then
    v_company := new.company_id;
    v_kind    := 'users';
    select exists (select 1 from public.company_members
                    where company_id = v_company and user_id = new.user_id)
      into v_exists;
  elsif tg_table_name = 'sales_reps' then
    v_company := new.company_id;
    v_kind    := 'reps';
    select exists (select 1 from public.sales_reps
                    where company_id = v_company and user_id = new.user_id)
      into v_exists;
  elsif tg_table_name = 'branches' then
    v_company := new.company_id;
    v_kind    := 'branches';
  elsif tg_table_name = 'products' then
    v_company := new.company_id;
    v_kind    := 'products';
  elsif tg_table_name = 'company_devices' then
    v_company := new.company_id;
    v_kind    := 'devices';
    select exists (select 1 from public.company_devices
                    where company_id = v_company and device_key = new.device_key)
      into v_exists;
  else
    return new;
  end if;
  if v_company is null then
    return new;
  end if;
  if v_exists then
    return new;
  end if;
  v_limit := public.company_plan_limit(v_company, v_kind);
  if v_limit is null then
    return new;
  end if;
  if v_kind = 'users'
     and not exists (select 1 from public.company_members where company_id = v_company) then
    return new;
  end if;
  v_usage := public.company_usage(v_company, v_kind);
  if v_usage >= v_limit then
    raise exception '%', public.plan_limit_message(v_company, v_kind, v_limit, v_usage)
      using errcode = 'check_violation',
            hint    = 'PLAN_LIMIT:' || v_kind,
            detail  = format('usage=%s limit=%s kind=%s', v_usage, v_limit, v_kind);
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_platform_admin_flag()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.is_platform_admin is distinct from old.is_platform_admin then
    -- ✅ الإصلاح: الاعتماد على دور قاعدة البيانات بدلاً من auth.uid() فقط
    if current_user in ('postgres', 'supabase_admin', 'service_role') then
      return new;
    end if;

    -- إذا كان المستخدم العادي يحاول التعديل، نتحقق إذا كان أدمن بالفعل
    if not exists (
      select 1
        from public.profiles p
       where p.user_id = auth.uid()
         and p.is_platform_admin = true
    ) then
      raise exception
        'Only an existing platform admin can change is_platform_admin'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_purchase_items_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_purchase_id uuid;
  v_status      text;
begin
  if tg_op = 'DELETE' then
    v_purchase_id := old.purchase_id;
  else
    v_purchase_id := new.purchase_id;
  end if;

  select status into v_status
    from public.purchases
   where id = v_purchase_id;

  if v_status is null then
    raise exception
      'Parent purchase % not found', v_purchase_id
      using errcode = 'check_violation';
  end if;

  if v_status <> 'draft' then
    raise exception
      'Cannot modify items of a % purchase', v_status
      using errcode = 'check_violation';
  end if;

  return coalesce(new, old);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_purchases_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.status <> 'draft' then
    raise exception
      'Purchases must be created with status = draft (got %)', new.status
      using errcode = 'check_violation';
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_purchases_paid_amount()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count int;
  v_sum   numeric(15,4);
begin
  -- إصلاح متعمَّد: الحارس بيقف لنفس الـtransaction بس.
  if coalesce(current_setting('hesaby.paid_amount_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- 1) المدفوع مقفول بعد ما الفاتورة تخرج من draft.
  if new.paid_amount is distinct from old.paid_amount
     and old.status <> 'draft' then
    raise exception using
      errcode = 'P0001',
      message = 'paid_amount_locked',
      detail  = format('Purchase %s is %s; paid_amount cannot change from %s to %s.',
                       old.id, old.status, old.paid_amount, new.paid_amount),
      hint    = 'سجّل دفعة مورد بدل ما تعدّل المبلغ.';
  end if;

  -- 2) التحقق عند التأكيد.
  if old.status = 'draft' and new.status = 'confirmed' then
    select count(*), coalesce(sum(sp.amount), 0)
      into v_count, v_sum
      from public.supplier_payments sp
     where sp.purchase_id = new.id;

    if v_count > 0 then
      if coalesce(new.paid_amount, 0) = 0 then
        raise exception using
          errcode = 'P0001',
          message = 'paid_amount_mismatch',
          detail  = format('Purchase %s has %s supplier payment(s) totalling %s but paid_amount is 0.',
                           new.id, v_count, v_sum),
          hint    = 'الفاتورة عليها دفعة مسجلة، المدفوع لازم يطابقها.';
      end if;

      if round(coalesce(new.paid_amount, 0), 4) <> round(v_sum, 4) then
        raise exception using
          errcode = 'P0001',
          message = 'paid_amount_mismatch',
          detail  = format('Purchase %s has supplier payments totalling %s but paid_amount is %s.',
                           new.id, v_sum, new.paid_amount),
          hint    = 'الفاتورة عليها دفعة مسجلة، المدفوع لازم يطابقها.';
      end if;
    end if;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_role_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Only concern ourselves with changes to the role.
  if new.role is not distinct from old.role then
    return new;
  end if;

  -- Direct DB access is always allowed.
  if auth.uid() is null then
    return new;
  end if;

  -- Promote-to-owner requires an existing owner in the same company.
  if new.role = 'owner' then
    if not exists (
      select 1
        from public.company_members m
       where m.company_id = new.company_id
         and m.user_id    = auth.uid()
         and m.is_active  = true
         and m.role       = 'owner'
    ) then
      raise exception
        'Only an existing owner can grant the owner role'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  -- Demote-from-owner also requires an existing owner (prevents removing
  -- the last owner implicitly; `guard_last_active_owner` covers the
  -- "leave zero owners" case separately).
  if old.role = 'owner' and new.role <> 'owner' then
    if not exists (
      select 1
        from public.company_members m
       where m.company_id = new.company_id
         and m.user_id    = auth.uid()
         and m.is_active  = true
         and m.role       = 'owner'
    ) then
      raise exception
        'Only an existing owner can remove the owner role'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_sale_items_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_sale_id uuid;
  v_status  text;
begin
  if tg_op = 'DELETE' then v_sale_id := old.sale_id; else v_sale_id := new.sale_id; end if;
  select status into v_status from public.sales where id = v_sale_id;
  if v_status is null then
    raise exception 'Parent sale % not found', v_sale_id using errcode = 'check_violation';
  end if;
  if v_status <> 'draft' then
    -- الاستثناء الوحيد: تثبيت التكلفة. كل الأعمدة التانية لازم تفضل زي ما هي.
    if tg_op = 'UPDATE'
       and new.unit_cost is distinct from old.unit_cost
       and row(
             new.sale_id, new.company_id, new.product_id, new.unit_id,
             new.quantity, new.unit_price, new.line_total, new.notes
           ) is not distinct from row(
             old.sale_id, old.company_id, old.product_id, old.unit_id,
             old.quantity, old.unit_price, old.line_total, old.notes
           )
    then
      return new;
    end if;

    raise exception 'Cannot modify items of a % sale', v_status using errcode = 'check_violation';
  end if;
  return coalesce(new, old);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_sale_permissions()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company      uuid;
  v_created_here boolean;
begin
  v_company := new.company_id;

  -- خدمة أو سكربت أو ترحيل: مفيش هوية JWT، مش شغلنا.
  if auth.uid() is null then
    return new;
  end if;

  -- مش عضو نشط: RLS أو حارس الـRPC هو اللي بيحكم.
  if not public.is_company_member(v_company) then
    return new;
  end if;

  -- INSERT: الفحص في سياسة الجدول (sales.create). التريجر بيسجّل بس إن الصف
  -- اتولد في المعاملة دي، عشان تحديث paid_amount اللي create_sale_draft
  -- بيعمله بعد الإدخال مباشرةً يتفهم كجزء من الإنشاء مش كتعديل مسودة.
  if tg_op = 'INSERT' then
    perform set_config('app.sale_created_here', new.id::text, true);
    return new;
  end if;

  -- ------------------------------------------------------------------ UPDATE
  if new.status is distinct from old.status then
    if new.status = 'confirmed' and old.status = 'draft' then
      if not public.has_permission(v_company, 'sales.confirm') then
        raise exception 'تأكيد الفواتير مسحوب من حسابك (sales.confirm). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    elsif new.status = 'cancelled' and old.status = 'confirmed' then
      if not public.has_permission(v_company, 'sales.cancel') then
        raise exception 'إلغاء فاتورة مؤكدة مسحوب من حسابك (sales.cancel). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    elsif new.status = 'cancelled' and old.status = 'draft' then
      if not public.has_permission(v_company, 'sales.delete') then
        raise exception 'مسح مسودة فاتورة مسحوب من حسابك (sales.delete). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    end if;
    -- أي انتقال تاني بيرفضه trg_sales_apply_status_change برسالته هو.
    return new;
  end if;

  -- أي تعديل من غير تغيير حالة = تعديل فاتورة → sales.edit. ده نفس اللي
  -- سياسة sales.update على اللايف كانت بتفرضه، فمفيش أي توسيع.
  -- الاستثناء الوحيد: التحديثات اللي بتحصل في نفس معاملة إنشاء الفاتورة
  -- (paid_amount اللي create_sale_draft بيزامنه، وإعادة حساب الإجماليات من
  -- بنود لسه بتتكتب).
  v_created_here :=
    coalesce(current_setting('app.sale_created_here', true), '') = old.id::text;
  if not v_created_here
     and not public.has_permission(v_company, 'sales.edit') then
    raise exception 'تعديل فاتورة مسحوب من حسابك (sales.edit). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_sale_return_items_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_status text;
  v_return_id uuid;
begin
  v_return_id := coalesce(new.return_id, old.return_id);

  select status
    into v_status
    from public.sale_returns
   where id = v_return_id;

  if v_status is null then
    return coalesce(new, old);
  end if;

  if v_status != 'draft' then
    raise exception 'Cannot modify items of a % return', v_status
      using errcode = '23514';
  end if;

  return coalesce(new, old);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.guard_sales_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.status <> 'draft' then
    raise exception
      'Sales must be created with status = draft (got %)', new.status
      using errcode = 'check_violation';
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  INSERT INTO public.profiles (user_id, full_name, is_platform_admin, created_at, updated_at)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.email),
    false,
    NOW(),
    NOW()
  )
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.has_company_role(p_company_id uuid, p_roles text[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select exists (
    select 1
      from public.company_members cm
     where cm.company_id = p_company_id
       and cm.user_id    = auth.uid()
       and cm.is_active  = true
       and cm.role       = any (p_roles)
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.has_permission(p_company_id uuid, p_permission text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select coalesce(
    (
      select
        case
          when m.role = 'owner' then true
          else not (p_permission = any(m.denied_permissions))
        end
      from public.company_members m
      where m.company_id = p_company_id
        and m.user_id    = auth.uid()
        and m.is_active  = true
      limit 1
    ),
    false
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.hesaby_reset_demo()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  c_email constant text := 'demo@hesaby.app';
  c_pass  constant text := 'HesabyDemo2026';
  v_uid uuid;
  v_co uuid;
  v_branch uuid;
  v_wh uuid;
  v_products uuid[];
  v_prices numeric[];
  v_customers uuid[];
  v_suppliers uuid[];
  v_p record;
  v_s uuid;
  v_total numeric;
  v_paid numeric;
  v_cust uuid;
  v_rep uuid;
  v_rep_user uuid;
  v_items jsonb;
  v_treasury uuid;
  v_date timestamptz;
  i int; j int; k int; n int; m int; sku int := 0;
begin
  -- الحارس على حساب الديمو بيسمح بتغيير الباسورد من هنا بس
  perform set_config('hesaby.demo_seed', 'on', true);

  -- ============ 1) مستخدم الديمو ============
  select id into v_uid from auth.users where email = c_email;

  if v_uid is null then
    v_uid := gen_random_uuid();
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new
    ) values (
      '00000000-0000-0000-0000-000000000000', v_uid, 'authenticated', 'authenticated',
      c_email, extensions.crypt(c_pass, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      jsonb_build_object('full_name', 'أحمد', 'email_verified', true),
      now(), now(), '', '', '', ''
    );
    insert into auth.identities (id, user_id, provider, provider_id, identity_data, created_at, updated_at)
    values (gen_random_uuid(), v_uid, 'email', v_uid::text,
            jsonb_build_object('sub', v_uid::text, 'email', c_email, 'email_verified', true),
            now(), now());
  else
    update auth.users
       set encrypted_password = extensions.crypt(c_pass, extensions.gen_salt('bf')),
           email_confirmed_at = coalesce(email_confirmed_at, now()),
           banned_until = null,
           deleted_at = null,
           updated_at = now()
     where id = v_uid;
  end if;

  insert into public.profiles (user_id, full_name)
  values (v_uid, 'أحمد')
  on conflict (user_id) do update set full_name = excluded.full_name, updated_at = now();

  -- ============ 2) امسح شركة الديمو القديمة وابدأ من الأول ============
  -- حارس «آخر مالك» بيتوقف لحظة المسح: الشركة كلها بتتمسح، مش العضوية بس.
  select company_id into v_co
    from public.company_members
   where user_id = v_uid and role = 'owner'
   limit 1;

  if v_co is not null then
    -- الحراس دي بتمنع حذف الفواتير/المشتريات نهائيًا (صح في التشغيل العادي).
    -- هنا بنمسح شركة الديمو كلها، فبنوقفهم لحظة المسح جوّه نفس المعاملة.
    alter table public.company_members disable trigger trg_company_members_guard_owner;
    alter table public.sales            disable trigger trg_sales_block_delete;
    alter table public.purchases        disable trigger trg_purchases_block_delete;
    alter table public.sale_returns     disable trigger trg_sale_returns_block_delete;
    alter table public.purchase_items   disable trigger trg_purchase_items_guard_mutation;
    alter table public.sale_items       disable trigger trg_sale_items_guard_mutation;
    alter table public.sale_return_items disable trigger trg_sale_return_items_guard_mutation;
    alter table public.employee_salaries disable trigger trg_prevent_unpay_paid_salary;

    delete from public.companies where id = v_co;

    alter table public.company_members enable trigger trg_company_members_guard_owner;
    alter table public.sales            enable trigger trg_sales_block_delete;
    alter table public.purchases        enable trigger trg_purchases_block_delete;
    alter table public.sale_returns     enable trigger trg_sale_returns_block_delete;
    alter table public.purchase_items   enable trigger trg_purchase_items_guard_mutation;
    alter table public.sale_items       enable trigger trg_sale_items_guard_mutation;
    alter table public.sale_return_items enable trigger trg_sale_return_items_guard_mutation;
    alter table public.employee_salaries enable trigger trg_prevent_unpay_paid_salary;
    v_co := null;
  end if;

  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  v_co := public.create_my_company('سوبر ماركت الأمانة');
  perform set_config('request.jwt.claims', '', true);

  -- ============ 3) بيانات الشركة ============
  update public.companies
     set legal_name            = 'سوبر ماركت الأمانة للتجارة',
         phone                 = '01001234567',
         email                 = c_email,
         address               = 'شارع الجمهورية، المنصورة، الدقهلية',
         tax_number            = '512-884-903',
         commercial_register   = '17422',
         subscription_status   = 'active',
         plan_id               = 'pro',
         billing_cycle         = 'yearly',
         subscribed_until      = now() + interval '5 years',
         subscription_started_at = now() - interval '90 days',
         trial_ends_at         = now() + interval '5 years',
         max_users             = 10,
         max_branches          = 3,
         updated_at            = now()
   where id = v_co;

  select id into v_branch from public.branches where company_id = v_co order by created_at limit 1;
  update public.branches
     set code = 'BR-01',
         address = 'شارع الجمهورية، المنصورة',
         phone = '01001234567'
   where id = v_branch;

  insert into public.warehouses (company_id, branch_id, name, kind)
  values (v_co, v_branch, 'المخزن الرئيسي', 'main')
  returning id into v_wh;

  -- خزنة الفرع الرئيسي: عليها الحركة النقدية، ومنها بتتحمّل عهدة المندوب
  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id)
  select v_co, v_branch, 'خزنة الفرع الرئيسي', 'main', a.id
    from public.cash_accounts a
   where a.company_id = v_co and a.type = 'cash'
   limit 1
  returning id into v_treasury;

  -- ============ 4) وحدات و تصنيفات ============
  insert into public.units (company_id, name, symbol) values
    (v_co, 'قطعة', 'قطعة'),
    (v_co, 'كرتونة', 'كرتونة'),
    (v_co, 'كيلو', 'كجم');

  insert into public.categories (company_id, name, sort_order) values
    (v_co, 'بقالة', 1),
    (v_co, 'مشروبات', 2),
    (v_co, 'ألبان وأجبان', 3),
    (v_co, 'منظفات', 4),
    (v_co, 'مخبوزات وحلويات', 5);

  -- ============ 5) الأصناف ============
  for v_p in
    select * from (values
      ('أرز مصري ١ كجم',        'بقالة',          'كيلو',  27.00,  32.00, 15),
      ('سكر أبيض ١ كجم',        'بقالة',          'كيلو',  30.00,  34.00, 15),
      ('مكرونة ٤٠٠ جم',          'بقالة',          'قطعة',  11.00,  14.00, 20),
      ('عدس أصفر ١ كجم',        'بقالة',          'كيلو',  45.00,  52.00, 10),
      ('زيت عباد الشمس ١ لتر',   'بقالة',          'قطعة',  70.00,  78.00, 12),
      ('شاي العروسة ١٠٠ فتلة',   'بقالة',          'قطعة',  40.00,  46.00, 10),
      ('نسكافيه ١٠٠ جم',        'بقالة',          'قطعة',  85.00,  95.00,  6),
      ('صلصة طماطم ٣٢٠ جم',     'بقالة',          'قطعة',   9.00,  12.00, 18),
      ('دقيق فاخر ١ كجم',       'بقالة',          'كيلو',  22.00,  26.00, 12),
      ('كوكاكولا ١.٥ لتر',      'مشروبات',        'قطعة',  21.00,  25.00, 24),
      ('بيبسي ١ لتر',           'مشروبات',        'قطعة',  18.00,  22.00, 24),
      ('عصير جهينة ١ لتر',      'مشروبات',        'قطعة',  16.00,  20.00, 18),
      ('مياه معدنية ١.٥ لتر',    'مشروبات',        'قطعة',   5.00,   7.00, 30),
      ('شاي ليبتون ٢٥٠ جم',     'مشروبات',        'قطعة',  50.00,  58.00,  8),
      ('لبن جهينة ١ لتر',       'ألبان وأجبان',   'قطعة',  33.00,  38.00, 12),
      ('زبادي ١٧٠ جم',          'ألبان وأجبان',   'قطعة',   6.00,   8.00, 24),
      ('جبنة بيضاء ٥٠٠ جم',     'ألبان وأجبان',   'قطعة',  65.00,  75.00,  8),
      ('جبنة رومي (كيلو)',      'ألبان وأجبان',   'كيلو', 290.00, 330.00,  5),
      ('بيض طبق ٣٠ بيضة',       'ألبان وأجبان',   'قطعة', 165.00, 185.00, 10),
      ('صابون سائل ١ لتر',      'منظفات',         'قطعة',  45.00,  55.00,  8),
      ('كلور ١ لتر',            'منظفات',         'قطعة',  14.00,  18.00, 10),
      ('مسحوق غسيل ٣ كجم',      'منظفات',         'قطعة', 160.00, 185.00,  6),
      ('معجون أسنان ١٠٠ مل',    'منظفات',         'قطعة',  28.00,  35.00,  8),
      ('توست أبيض',             'مخبوزات وحلويات','قطعة',  23.00,  28.00, 10),
      ('بسكويت شاي',            'مخبوزات وحلويات','قطعة',  12.00,  15.00, 20),
      ('كرواسون بالشوكولاتة',   'مخبوزات وحلويات','قطعة',   7.00,  10.00, 15)
    ) as t(pname, cat, unit, cost, price, minstock)
  loop
    sku := sku + 1;
    insert into public.products (
      company_id, category_id, default_unit_id, name, sku, barcode,
      cost_price, selling_price, min_stock
    ) values (
      v_co,
      (select id from public.categories where company_id = v_co and name = v_p.cat),
      (select id from public.units where company_id = v_co and name = v_p.unit),
      v_p.pname,
      'SKU-' || lpad(sku::text, 4, '0'),
      '62210' || lpad((100000 + sku)::text, 8, '0'),
      v_p.cost, v_p.price, v_p.minstock
    );
  end loop;

  -- ============ 6) الموردين والعملاء ============
  insert into public.suppliers (company_id, name, code, phone, address) values
    (v_co, 'شركة النيل للمشروبات',      'SUP-01', '01023456789', 'المنطقة الصناعية، طلخا'),
    (v_co, 'مزارع الدلتا للألبان',      'SUP-02', '01112345678', 'طريق المنصورة - ميت غمر'),
    (v_co, 'الجملة الحديثة للمنظفات',   'SUP-03', '01234567891', 'سوق الجملة، المنصورة'),
    (v_co, 'مخبز السنطة',               'SUP-04', '01098765432', 'السنطة، الغربية');

  insert into public.customers (company_id, name, code, phone, address) values
    (v_co, 'مطعم الشرق',                'CUS-01', '01011112222', 'شارع الجمهورية، المنصورة'),
    (v_co, 'كافيه النخيل',              'CUS-02', '01122223333', 'شارع قناة السويس، المنصورة'),
    (v_co, 'بقالة الحاج سيد',           'CUS-03', '01233334444', 'المشاية، المنصورة'),
    (v_co, 'سوبر ماركت الوفاء',         'CUS-04', '01044445555', 'طلخا'),
    (v_co, 'مدرسة النور الخاصة',        'CUS-05', '01155556666', 'شارع الجيش، المنصورة'),
    (v_co, 'ورشة الأمل للنجارة',        'CUS-06', '01266667777', 'المنطقة الصناعية'),
    (v_co, 'أ. محمود عبد الرحمن',       'CUS-07', '01077778888', 'شارع بورسعيد'),
    (v_co, 'شركة الأمانة للتوزيع',      'CUS-08', '01188889999', 'ميت غمر');

  select array_agg(id order by name), array_agg(selling_price order by name)
    into v_products, v_prices
    from public.products where company_id = v_co;
  select array_agg(id order by name) into v_customers from public.customers where company_id = v_co;
  select array_agg(id order by name) into v_suppliers from public.suppliers where company_id = v_co;

  n := array_length(v_products, 1);
  m := array_length(v_customers, 1);

  -- ============ 6ب) مندوب المبيعات ============
  -- مندوب بيدخل من تطبيق المندوب (مش عضو في تطبيق المحل)، واسمه بيظهر
  -- في صفحة الفريق وفي تقارير المندوبين.
  select id into v_rep_user from auth.users where email = 'khaled01@hesaby.local';
  if v_rep_user is null then
    v_rep_user := gen_random_uuid();
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new
    ) values (
      '00000000-0000-0000-0000-000000000000', v_rep_user, 'authenticated', 'authenticated',
      'khaled01@hesaby.local', extensions.crypt('HesabyDemo2026', extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      jsonb_build_object('full_name', 'خالد إبراهيم', 'email_verified', true),
      now(), now(), '', '', '', ''
    );
    insert into auth.identities (id, user_id, provider, provider_id, identity_data, created_at, updated_at)
    values (gen_random_uuid(), v_rep_user, 'email', v_rep_user::text,
            jsonb_build_object('sub', v_rep_user::text, 'email', 'khaled01@hesaby.local', 'email_verified', true),
            now(), now());
  end if;

  update auth.users
     set encrypted_password = extensions.crypt('HesabyDemo2026', extensions.gen_salt('bf')),
         email_confirmed_at = coalesce(email_confirmed_at, now()),
         updated_at = now()
   where id = v_rep_user;

  insert into public.profiles (user_id, full_name)
  values (v_rep_user, 'خالد إبراهيم')
  on conflict (user_id) do update set full_name = excluded.full_name, updated_at = now();

  -- تطبيق المندوب بيقرأ العضوية الأول (company_members) وبعدها sales_reps،
  -- فالمندوب لازم يكون عضو نشط في الشركة بكود دخول شغّال.
  insert into public.company_members (company_id, user_id, role)
  values (v_co, v_rep_user, 'cashier')
  on conflict (company_id, user_id) do nothing;

  insert into public.sales_reps (
    company_id, user_id, rep_type, branch_id, employee_code, phone, region, is_active
  ) values (
    v_co, v_rep_user, 'custody', v_branch, 'khaled01', '01198765432', 'المنصورة وطلخا', true
  )
  on conflict (company_id, user_id) do update
    set is_active = true, updated_at = now()
  returning id into v_rep;

  -- ============ 7) مشتريات (بضاعة افتتاحية) ============
  -- الحركات النقدية القديمة مش مربوطة بوردية مفتوحة، فبنوقف حارس الوردية هنا بس.
  perform set_config('hesaby.cash_shift_guard', 'off', true);

  -- رصيد افتتاحي للخزنة، عشان الدرج يبدأ موجب زي أي محل شغال
  insert into public.cash_transactions (
    company_id, branch_id, account_id, treasury_id, direction, amount,
    source_type, notes, recorded_by
  )
  select v_co, v_branch, a.id, v_treasury, 'in', 150000, 'opening',
         'رصيد افتتاحي للخزنة', v_uid
    from public.cash_accounts a
   where a.company_id = v_co and a.type = 'cash'
   limit 1;

  for k in 1..6 loop
    insert into public.purchases (
      company_id, branch_id, supplier_id, invoice_number, purchase_date,
      status, created_by, payment_method
    ) values (
      v_co, v_branch, v_suppliers[1 + ((k - 1) % array_length(v_suppliers, 1))],
      'PO-' || (1000 + k), current_date - (34 - k * 5), 'draft', v_uid, 'cash'
    ) returning id into v_s;

    for i in 1..n loop
      if ((i - 1) % 6) = (k - 1) then
        insert into public.purchase_items (
          company_id, purchase_id, product_id, unit_id, quantity, unit_cost, line_total
        )
        select v_co, v_s, p.id, p.default_unit_id,
               40 + ((i * k) % 45), p.cost_price, 0
          from public.products p where p.id = v_products[i];
      end if;
    end loop;

    select total into v_total from public.purchases where id = v_s;
    update public.purchases set status = 'confirmed', paid_amount = v_total where id = v_s;
  end loop;

  -- ============ 7ب) عهدة المندوب (بضاعة + نقدية) ============
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform public.admin_grant_rep_custody(v_co, v_rep);

  select jsonb_agg(jsonb_build_object('product_id', t.id, 'quantity', t.qty))
    into v_items
    from (select id, 25 as qty
            from public.products
           where company_id = v_co
           order by name
           limit 10) t;

  perform public.custody_transfer_stock(v_co, v_rep, 'assign', v_items, 'تحميل عهدة بداية الشهر');
  perform public.custody_transfer_cash(v_co, v_rep, 'assign', 2500, 'عهدة نقدية لتحصيل العملاء');
  perform set_config('request.jwt.claims', '', true);

  -- ============ 8) مبيعات آخر ٣ أسابيع ============
  for k in 1..54 loop
    -- التواريخ طالعة من الأقدم للأحدث، عشان أرقام الفواتير تطلع متسلسلة
    v_date := now()
              - make_interval(days  => greatest(0, 20 - ((k * 21) / 55)),
                              hours => (k % 4),
                              mins  => ((k * 7) % 60));
    v_cust := case when k % 3 = 0 then v_customers[1 + (k % m)] else null end;

    insert into public.sales (
      company_id, branch_id, customer_id, sale_date, status, created_by, sales_rep_id
    ) values (
      v_co, v_branch, v_cust, v_date, 'draft', v_uid,
      case when k % 4 = 0 then v_rep else null end
    )
    returning id into v_s;

    for j in 1..(1 + (k % 3)) loop
      -- فاتورة المندوب بتتخصم من عهدته، فبتتباع من أول ١٠ أصناف المحمّلة
      if k % 4 = 0 then
        i := 1 + ((k * 7 + j * 11) % 10);
      else
        i := 1 + ((k * 7 + j * 11) % n);
      end if;
      insert into public.sale_items (
        company_id, sale_id, product_id, unit_id, quantity, unit_price, line_total
      )
      select v_co, v_s, p.id, p.default_unit_id,
             case when k % 4 = 0 then 1 + ((k + j) % 2) else 1 + ((k + j) % 4) end,
             v_prices[i], 0
        from public.products p where p.id = v_products[i];
    end loop;

    select total into v_total from public.sales where id = v_s;

    if v_cust is null then
      v_paid := v_total;
      insert into public.sale_payments (company_id, sale_id, amount, payment_method, created_by)
      values (v_co, v_s, v_paid, 'cash', v_uid);
    else
      v_paid := round(v_total * (case when k % 2 = 0 then 0.4 else 0.7 end), 2);
      insert into public.sale_payments (company_id, sale_id, amount, payment_method, created_by)
      values (v_co, v_s, v_paid, case when k % 4 = 0 then 'card' else 'cash' end, v_uid);
    end if;

    update public.sales set status = 'confirmed', paid_amount = v_paid where id = v_s;
  end loop;

  -- ============ 9) مرتجعين ============
  for k in 1..2 loop
    select s.id, s.customer_id into v_s, v_cust
      from public.sales s
     where s.company_id = v_co and s.status = 'confirmed'
     order by s.sale_date desc
     offset (k - 1) limit 1;

    insert into public.sale_returns (
      company_id, branch_id, sale_id, customer_id, return_date, status,
      refund_method, created_by, notes
    ) values (
      v_co, v_branch, v_s, v_cust, current_date - (k * 2), 'draft',
      'cash', v_uid, 'مرتجع من العميل'
    ) returning id into v_wh;  -- v_wh مستخدم كمتغير مؤقت هنا

    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total
    )
    select v_co, v_wh, si.id, si.product_id, si.unit_id, 1, si.unit_price, 0
      from public.sale_items si where si.sale_id = v_s limit 1;

    update public.sale_returns set status = 'confirmed' where id = v_wh;
  end loop;

  -- ============ 9ب) زيارات المندوب ============
  insert into public.sales_rep_visits (
    company_id, sales_rep_id, customer_id, visit_date, purpose, notes,
    latitude, longitude, client_uuid
  )
  select v_co, v_rep, c.id,
         now() - make_interval(days => (g.n % 12), hours => (g.n % 7)),
         'general',
         case when g.n % 3 = 0 then 'تحصيل ومتابعة الرصيد' else 'زيارة دورية وعرض الأصناف الجديدة' end,
         31.0400 + (g.n * 0.0007), 31.3800 + (g.n * 0.0009), gen_random_uuid()
    from generate_series(1, 9) as g(n)
    join public.customers c on c.id = v_customers[1 + (g.n % m)];

  -- ============ 9ج) الموظفين والرواتب والسلف ============
  insert into public.employees (
    company_id, full_name, phone, position, hire_date, base_salary, is_active, created_by
  ) values
    (v_co, 'أحمد فتحي',      '01012345678', 'كاشير',              current_date - 420, 6500, true, v_uid),
    (v_co, 'محمود عبد العال', '01123456789', 'أمين مخزن',           current_date - 300, 7000, true, v_uid),
    (v_co, 'خالد إبراهيم',    '01198765432', 'مندوب مبيعات',        current_date - 210, 6000, true, v_uid),
    (v_co, 'نهى سامي',        '01234567890', 'محاسبة',              current_date - 150, 8000, true, v_uid),
    (v_co, 'سيد الشربيني',    '01098765432', 'عامل تحميل وتغليف',   current_date -  95, 5000, true, v_uid);

  insert into public.employee_salaries (
    company_id, employee_id, salary_month, base_amount, bonuses, deductions,
    advances_deducted, net_amount, payment_method, paid_at, created_by
  )
  select v_co, e.id, (date_trunc('month', now()) - interval '1 month')::date,
         e.base_salary, 0, 0, 0, e.base_salary, 'cash',
         (date_trunc('month', now()) - interval '1 day' + interval '10 hours'), v_uid
    from public.employees e
   where e.company_id = v_co;

  insert into public.employee_advances (
    company_id, employee_id, amount, remaining_amount, advance_date, reason, status, created_by
  )
  select v_co, e.id, a.amt, a.amt, current_date - a.days_ago, a.reason, 'open', v_uid
    from public.employees e
    join (values ('أحمد فتحي', 500.00, 9, 'سلفة شخصية'),
                 ('سيد الشربيني', 300.00, 4, 'سلفة ظروف طارئة')) as a(name, amt, days_ago, reason)
      on a.name = e.full_name
   where e.company_id = v_co;

  -- ============ 10) مصاريف ============
  insert into public.expenses (
    company_id, branch_id, description, amount, expense_date, payment_method, created_by
  ) values
    (v_co, v_branch, 'إيجار المحل — الشهر الماضي',      4500.00, current_date - 26, 'cash', v_uid),
    (v_co, v_branch, 'فاتورة كهرباء',                   860.00, current_date - 18, 'cash', v_uid),
    (v_co, v_branch, 'فاتورة إنترنت',                   320.00, current_date - 12, 'cash', v_uid),
    (v_co, v_branch, 'نقل بضاعة من سوق الجملة',         400.00, current_date -  9, 'cash', v_uid),
    (v_co, v_branch, 'صيانة ثلاجة العرض',               650.00, current_date -  5, 'cash', v_uid),
    (v_co, v_branch, 'أكياس وشنط تغليف',                280.00, current_date -  2, 'cash', v_uid);

  perform set_config('hesaby.cash_shift_guard', 'on', true);

  -- صنفين قربوا يخلصوا، عشان شاشة «قارب على النفاد» تبقى ليها معنى
  update public.products p
     set min_stock = ib.quantity_on_hand + 4
    from public.inventory_balances ib
   where ib.product_id = p.id
     and ib.company_id = v_co
     and p.name in ('جبنة رومي (كيلو)', 'نسكافيه ١٠٠ جم');

  -- حركات الكاش اللي جاية من المشتريات والمصاريف والرواتب مش بتربط خزنة،
  -- فبنربطها بخزنة الفرع عشان رصيد الخزنة ورصيد الحساب يبقوا نفس الرقم.
  update public.cash_transactions
     set treasury_id = v_treasury
   where company_id = v_co
     and treasury_id is null;

  -- ============ 11) وردية مفتوحة النهاردة ============
  insert into public.shifts (
    company_id, branch_id, cashier_id, user_id, opened_at,
    opening_balance, opening_float, status, business_date
  ) values (
    v_co, v_branch, v_uid, v_uid, now() - interval '2 hours',
    500.00, 500.00, 'open', (now() at time zone 'Africa/Cairo')::date
  );

  return v_co;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select exists (
    select 1
      from public.admin_staff s
     where s.user_id = auth.uid()
       and s.is_active
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.is_branch_member(p_branch_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select exists (
    select 1
      from public.branch_members bm
     where bm.branch_id = p_branch_id
       and bm.user_id   = auth.uid()
       and bm.is_active = true
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.is_company_manager(target_company_id uuid)
 RETURNS boolean
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.company_members
    WHERE company_id = target_company_id
      AND user_id = auth.uid()
      AND role IN ('owner', 'manager')
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.is_company_member(p_company_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.is_my_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
           (select p.is_platform_admin from public.profiles p
             where p.user_id = auth.uid()),
           false
         );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.is_platform_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select coalesce(
    (
      select p.is_platform_admin
        from public.profiles p
       where p.user_id = auth.uid()
    ),
    false
  );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.is_super_admin()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare
    v_role text;
begin
    select role into v_role
    from public.profiles
    where id = auth.uid();
    return v_role = 'super_admin';
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.log_audit_event(p_action text, p_target_type text, p_target_id uuid, p_details jsonb DEFAULT '{}'::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_actor_id uuid := auth.uid();
    v_actor_email text;
BEGIN
    SELECT email INTO v_actor_email FROM auth.users WHERE id = v_actor_id;
    
    INSERT INTO public.audit_logs (actor_id, actor_email, action, target_type, target_id, details)
    VALUES (v_actor_id, v_actor_email, p_action, p_target_type, p_target_id, p_details);
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.log_audit_event(p_action text, p_entity_type text, p_entity_id uuid, p_entity_label text DEFAULT NULL::text, p_reason text DEFAULT NULL::text, p_before jsonb DEFAULT NULL::jsonb, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_actor_id uuid := auth.uid();
    v_actor_email text;
BEGIN
    SELECT email INTO v_actor_email FROM auth.users WHERE id = v_actor_id;
    
    INSERT INTO public.audit_logs (
        actor_user_id, actor_email, action, entity_type, entity_id, entity_label, reason, before_state, after_state
    )
    VALUES (
        v_actor_id, v_actor_email, p_action, p_entity_type, p_entity_id, p_entity_label, p_reason, p_before, p_after
    );
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.log_login_failure(p_email text, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_ip    text := split_part(coalesce(public.request_header('x-forwarded-for'), ''), ',', 1);
begin
  -- شكل بريد فقط، ولا شيء آخر
  if v_email = '' or length(v_email) > 254 or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    return;
  end if;

  -- حد لكل بريد ولكل المنصة في الساعة (يمنع استخدامها لتضخيم الجدول)
  if (select count(*) from public.login_events e
       where lower(e.email) = v_email and not e.success
         and e.created_at >= now() - interval '1 hour') >= 20 then
    return;
  end if;
  if (select count(*) from public.login_events e
       where not e.success and e.created_at >= now() - interval '1 hour') >= 200 then
    return;
  end if;

  -- حد لكل عنوان IP: ١٠ محاولات في الساعة (يمنع مصدر واحد من ملء الحصة العامة)
  if v_ip ~ '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'
     and (select count(*) from public.login_events e
           where not e.success and e.ip = v_ip::inet
             and e.created_at >= now() - interval '1 hour') >= 10 then
    return;
  end if;

  insert into public.login_events (user_id, email, success, reason, ip, user_agent)
  values (
    (select u.id from auth.users u where lower(u.email) = v_email limit 1),
    v_email,
    false,
    left(coalesce(nullif(btrim(p_reason), ''), 'invalid_credentials'), 200),
    case when v_ip ~ '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' then v_ip::inet else null end,
    left(public.request_header('user-agent'), 300)
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.mark_all_notifications_read()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count integer := 0;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  with inserted as (
    insert into public.notification_reads (notification_id, user_id)
    select n.id, auth.uid()
      from public.notifications n
     where (n.user_id is null or n.user_id = auth.uid())
       and not exists (
         select 1
           from public.notification_reads r
          where r.notification_id = n.id
            and r.user_id = auth.uid()
       )
    on conflict (notification_id, user_id) do nothing
    returning 1
  )
  select count(*)::integer into v_count from inserted;

  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.mark_notification_read(p_notification_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.notification_reads (notification_id, user_id)
  select n.id, auth.uid()
    from public.notifications n
   where n.id = p_notification_id
     and public.is_company_member(n.company_id)
     and (n.user_id is null or n.user_id = auth.uid())
  on conflict (notification_id, user_id) do nothing;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.my_notifications(p_company_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_only_unread boolean DEFAULT false)
 RETURNS TABLE(id uuid, company_id uuid, type text, severity text, title text, body text, route text, entity_id uuid, created_at timestamp with time zone, is_read boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'auth'
AS $function$
  select n.id,
         n.company_id,
         n.type,
         n.severity,
         n.title,
         n.body,
         n.route,
         n.entity_id,
         n.created_at,
         (r.notification_id is not null) as is_read
    from public.notifications n
    left join public.notification_reads r
      on r.notification_id = n.id
     and r.user_id = auth.uid()
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = auth.uid())
     and (p_only_unread is not true or r.notification_id is null)
   order by n.created_at desc
   limit least(greatest(coalesce(p_limit, 50), 1), 200);
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.my_unread_notification_count(p_company_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'auth'
AS $function$
  select count(*)::integer
    from public.notifications n
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = auth.uid())
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = auth.uid()
     );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.next_invoice_number(p_device_id text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_next BIGINT;
    v_year TEXT;
    v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN
        RAISE EXCEPTION 'No tenant' USING errcode='P0001';
    END IF;

    v_year := TO_CHAR(NOW(), 'YY');

    -- عداد واحد لكل مستأجر/سنة (device_id ثابت = 'GLOBAL')
    INSERT INTO invoice_counters (tenant_id, year, device_id, last_number)
    VALUES (v_tenant, v_year, 'GLOBAL', 1)
    ON CONFLICT (tenant_id, year, device_id)
    DO UPDATE SET last_number = invoice_counters.last_number + 1,
                  updated_at = NOW()
    RETURNING last_number INTO v_next;

    RETURN 'INV-' || v_year || '-' || LPAD(v_next::TEXT, 5, '0');
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.next_invoice_number()
 RETURNS text
 LANGUAGE plpgsql
AS $function$
DECLARE
    year_prefix TEXT;
    current_val INTEGER;
BEGIN
    year_prefix := to_char(CURRENT_DATE, 'YY');

    -- قفل الصف للعام الحالي لمنع التكرار
    INSERT INTO sequences (name, value)
    VALUES (year_prefix, 1)
    ON CONFLICT (name)
    DO UPDATE SET value = sequences.value + 1
    RETURNING value INTO current_val;

    RETURN year_prefix || '-' || LPAD(current_val::TEXT, 4, '0');
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.next_invoice_number(p_tenant_id uuid)
 RETURNS text
 LANGUAGE plpgsql
AS $function$
DECLARE
    year_part TEXT;
    counter INT;
BEGIN
    year_part := TO_CHAR(NOW(), 'YY');
    SELECT COUNT(*) + 1 INTO counter FROM invoices WHERE tenant_id = p_tenant_id;
    RETURN year_part || '-' || LPAD(counter::TEXT, 4, '0');
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.next_purchase_invoice_number(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_year integer;
  v_next integer;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'الوصول لترقيم فواتير المشتريات مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

  v_year := extract(year from now())::integer;

  insert into public.company_invoice_counters (
    company_id,
    year,
    last_purchase_number
  )
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_purchase_number =
          public.company_invoice_counters.last_purchase_number + 1,
        updated_at = now()
  returning last_purchase_number into v_next;

  return format('PUR-%s-%s', v_year, lpad(v_next::text, 4, '0'));
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.next_sale_invoice_number(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_year int := extract(year from now())::int;
  v_next bigint;
begin
  insert into public.company_invoice_counters (company_id, year, last_sale_number)
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_sale_number = public.company_invoice_counters.last_sale_number + 1,
        updated_at = now()
  returning last_sale_number into v_next;

  return 'INV-' || v_year || '-' || lpad(v_next::text, 4, '0');
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.next_sale_return_number(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_year int := extract(year from now())::int;
  v_next bigint;
begin
  insert into public.company_invoice_counters
    (company_id, year, last_sale_number, last_return_number)
  values
    (p_company_id, v_year, 0, 1)
  on conflict (company_id, year) do update
    set last_return_number =
          public.company_invoice_counters.last_return_number + 1,
        updated_at = now()
  returning last_return_number into v_next;

  return 'RET-' || v_year || '-' || lpad(v_next::text, 4, '0');
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.next_sequence(p_name text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_next BIGINT; v_year TEXT; v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;
    v_year := TO_CHAR(NOW(), 'YY');
    INSERT INTO sequences (tenant_id, name, current_value, updated_at)
    VALUES (v_tenant, p_name, 1, NOW())
    ON CONFLICT (tenant_id, name)
    DO UPDATE SET current_value = sequences.current_value + 1, updated_at = NOW()
    RETURNING current_value INTO v_next;
    RETURN v_year || '-' || LPAD(v_next::TEXT, 4, '0');
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_app_release()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_url   text := nullif(btrim(coalesce(new.download_url, '')), '');
  v_title text;
  v_body  text;
  v_key   text;
  r       record;
begin
  if new.build_number is null or new.build_number <= 0 then
    return new;
  end if;

  v_title := (case when coalesce(new.is_mandatory, false)
                   then 'تحديث إجباري: الإصدار '
                   else 'تحديث جديد متوفر: الإصدار ' end)
             || coalesce(new.version_name, new.build_number::text);

  v_body := coalesce(
    nullif(btrim(coalesce(new.release_notes, '')), ''),
    'اضغط لتحميل التحديث الجديد.'
  );

  if v_url is not null then
    v_body := v_body || ' · ' || v_url;
  end if;

  v_body := left(v_body, 950);

  v_key := 'app_release:' || new.build_number::text;

  for r in select c.id from public.companies c loop
    perform public.notify_company(
      r.id, 'app_update', 'info', v_title, v_body, null, new.id, v_key
    );
  end loop;

  return new;
exception
  when others then
    return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_company(p_company_id uuid, p_type text, p_severity text, p_title text, p_body text DEFAULT NULL::text, p_route text DEFAULT NULL::text, p_entity_id uuid DEFAULT NULL::uuid, p_dedupe_key text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id uuid;
begin
  insert into public.notifications (
    company_id, type, severity, title, body, route, entity_id, dedupe_key
  ) values (
    p_company_id,
    p_type,
    coalesce(nullif(trim(p_severity), ''), 'info'),
    p_title,
    p_body,
    p_route,
    p_entity_id,
    p_dedupe_key
  )
  on conflict (company_id, dedupe_key) where dedupe_key is not null do nothing
  returning id into v_id;

  -- NULL means "already there": the dedupe key was used before.
  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_managers_except(p_company_id uuid, p_actor_user_id uuid, p_type text, p_severity text, p_title text, p_body text DEFAULT NULL::text, p_route text DEFAULT NULL::text, p_entity_id uuid DEFAULT NULL::uuid, p_dedupe_prefix text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count integer := 0;
  v_member record;
begin
  if p_company_id is null then
    return 0;
  end if;

  for v_member in
    select cm.user_id
      from public.company_members cm
     where cm.company_id = p_company_id
       and cm.role in ('owner', 'admin', 'manager')
       and coalesce(cm.is_active, true)
       and cm.user_id is not null
       -- is distinct from: العمود ممكن يكون NULL، و<> مع NULL بترجع NULL
       -- (يعني الصف بيتشال بالغلط).
       and (p_actor_user_id is null or cm.user_id is distinct from p_actor_user_id)
  loop
    perform public.notify_user(
      p_company_id => p_company_id,
      p_user_id    => v_member.user_id,
      p_type       => p_type,
      p_severity   => p_severity,
      p_title      => p_title,
      p_body       => p_body,
      p_route      => p_route,
      p_entity_id  => p_entity_id,
      -- المفتاح لكل مستخدم: نفس الحدث ما بيتكررش لنفس الشخص، لكن كل شخص
      -- بياخد صفّه.
      p_dedupe_key => case
                        when p_dedupe_prefix is null then null
                        else p_dedupe_prefix || ':' || v_member.user_id::text
                      end
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_open_shift_reminders(p_force boolean DEFAULT false)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_now_cairo timestamp := (now() at time zone 'Africa/Cairo');
  v_today     date      := v_now_cairo::date;
  v_hour      integer   := extract(hour from v_now_cairo)::integer;
  v_sent      integer   := 0;
  v_route     text      := 'shifts';
  r           record;
begin
  -- الباب الزمني: ٢١:٠٠ بتوقيت القاهرة. الكرون كل ساعة، والقرار هنا.
  if not p_force and v_hour <> 21 then
    return 0;
  end if;

  -- ١) صاحب الوردية: إشعار واحد بعدد وردياته المفتوحة.
  for r in
    select s.company_id,
           s.user_id,
           count(*) as open_shifts
      from public.shifts s
      join public.company_members cm
        on cm.company_id = s.company_id
       and cm.user_id    = s.user_id
       and cm.is_active
     where s.status  = 'open'
       and s.user_id is not null
     group by s.company_id, s.user_id
  loop
    if public.notify_user(
         p_company_id => r.company_id,
         p_user_id    => r.user_id,
         p_type       => 'shift_open_reminder',
         p_severity   => 'warning',
         p_title      => 'وردية لسه مفتوحة',
         p_body       => case
                           when r.open_shifts = 1 then
                             'ورديتك لسه مفتوحة. اقفلها بالمعدود والفرق قبل آخر اليوم — أول حركة كاش بكرة هتتوقف لحد ما تتقفل.'
                           else
                             format('عندك %s ورديات مفتوحة. اقفلهم بالمعدود والفرق قبل آخر اليوم — أول حركة كاش بكرة هتتوقف لحد ما يتقفلوا.', r.open_shifts)
                         end,
         p_route      => v_route,
         p_dedupe_key => 'shift_open_reminder:' || r.user_id::text || ':' || v_today::text
       ) is not null then
      v_sent := v_sent + 1;
    end if;
  end loop;

  -- ٢) owner/admin: نسخة واحدة للشركة. نفس الـdedupe_key لو الشخص نفسه صاحب
  -- وردية، فالـinsert بيتخطى (on conflict do nothing) ومايتكررش عليه.
  for r in
    select cm.company_id,
           cm.user_id,
           count(distinct s.id) as open_shifts
      from public.company_members cm
      join public.shifts s
        on s.company_id = cm.company_id
       and s.status     = 'open'
     where cm.is_active
       and cm.role in ('owner', 'admin')
       and cm.user_id is not null
     group by cm.company_id, cm.user_id
  loop
    if public.notify_user(
         p_company_id => r.company_id,
         p_user_id    => r.user_id,
         p_type       => 'shift_open_reminder',
         p_severity   => 'warning',
         p_title      => 'ورديات لسه مفتوحة',
         p_body       => case
                           when r.open_shifts = 1 then
                             'فيه وردية مفتوحة على الشركة. اقفلها بالمعدود والفرق قبل آخر اليوم — أول حركة كاش بكرة هتتوقف لحد ما تتقفل.'
                           else
                             format('فيه %s ورديات مفتوحة على الشركة. اقفلهم بالمعدود والفرق قبل آخر اليوم — أول حركة كاش بكرة هتتوقف لحد ما يتقفلوا.', r.open_shifts)
                         end,
         p_route      => v_route,
         p_dedupe_key => 'shift_open_reminder:' || r.user_id::text || ':' || v_today::text
       ) is not null then
      v_sent := v_sent + 1;
    end if;
  end loop;

  return v_sent;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_return_confirmed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_number text;
  v_method text;
  v_body   text;
begin
  if new.status <> 'confirmed' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status is not distinct from 'confirmed' then
    return new;
  end if;

  v_number := coalesce(nullif(btrim(new.return_number), ''), left(new.id::text, 8));

  v_method := case lower(coalesce(new.refund_method, 'none'))
                when 'cash' then 'استرداد نقدي'
                when 'card' then 'استرداد على البطاقة'
                when 'credit_note' then 'خصم من رصيد العميل'
                else 'بدون استرداد'
              end;

  v_body := 'إجمالي ' || to_char(coalesce(new.total, 0), 'FM999G999G990D00') || ' — ' || v_method;

  perform public.notify_managers_except(
    p_company_id    => new.company_id,
    p_actor_user_id => new.created_by,
    p_type          => 'return_created',
    p_severity      => 'warning',
    p_title         => 'مرتجع جديد ' || v_number,
    p_body          => v_body,
    -- مفيش مسار للمرتجعات في جدول التنقّل، فالحقل فاضي بدل اختراع مسار.
    p_route         => null,
    p_entity_id     => new.id,
    p_dedupe_prefix => 'return:' || new.id::text
  );

  return new;
exception
  when others then
    -- إشعار ما يفشّلش حفظ المرتجع أبداً.
    return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_roles(p_company_id uuid, p_roles text[], p_type text, p_severity text, p_title text, p_body text DEFAULT NULL::text, p_route text DEFAULT NULL::text, p_entity_id uuid DEFAULT NULL::uuid, p_dedupe_prefix text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count integer := 0;
  v_member record;
begin
  if p_company_id is null or p_roles is null or array_length(p_roles, 1) is null then
    return 0;
  end if;

  for v_member in
    select cm.user_id
      from public.company_members cm
     where cm.company_id = p_company_id
       and cm.role = any (p_roles)
       and coalesce(cm.is_active, true)
       and cm.user_id is not null
  loop
    perform public.notify_user(
      p_company_id => p_company_id,
      p_user_id    => v_member.user_id,
      p_type       => p_type,
      p_severity   => p_severity,
      p_title      => p_title,
      p_body       => p_body,
      p_route      => p_route,
      p_entity_id  => p_entity_id,
      p_dedupe_key => case
                        when p_dedupe_prefix is null then null
                        else p_dedupe_prefix || ':' || v_member.user_id::text
                      end
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_sale_cancelled()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_number text;
  v_actor  text;
begin
  if new.status <> 'cancelled' or old.status is not distinct from 'cancelled' then
    return new;
  end if;

  v_number := coalesce(nullif(trim(new.invoice_number), ''), left(new.id::text, 8));

  select nullif(trim(p.full_name), '')
    into v_actor
    from public.profiles p
   where p.user_id = auth.uid();

  perform public.notify_managers_except(
    p_company_id    => new.company_id,
    p_actor_user_id => auth.uid(),
    p_type          => 'sale_cancelled',
    p_severity      => 'warning',
    p_title         => 'إلغاء فاتورة ' || v_number,
    p_body          => coalesce(v_actor, 'مستخدم')
                       || ' لغى فاتورة بمبلغ '
                       || to_char(coalesce(new.total, 0), 'FM999G999G990D00'),
    p_route         => 'sales',
    p_entity_id     => new.id,
    p_dedupe_prefix => 'sale_cancel:' || new.id::text
  );

  return new;
exception
  when others then
    -- الإلغاء ما يفشلش عشان إشعار. الخطأ بيتسجل في اللوجز بس.
    return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_sale_confirmed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_number text;
begin
  if new.status <> 'confirmed' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status is not distinct from 'confirmed' then
    return new;
  end if;

  v_number := coalesce(nullif(trim(new.invoice_number), ''), left(new.id::text, 8));

  perform public.notify_managers_except(
    p_company_id    => new.company_id,
    p_actor_user_id => new.created_by,
    p_type          => 'sale_created',
    p_severity      => 'info',
    p_title         => 'فاتورة جديدة ' || v_number,
    p_body          => 'إجمالي ' || to_char(coalesce(new.total, 0), 'FM999G999G990D00'),
    -- اسم المسار اللي التطبيق بيعرفه في جدول التنقّل (AppRouter.salesName).
    p_route         => 'sales',
    p_entity_id     => new.id,
    p_dedupe_prefix => 'sale:' || new.id::text
  );

  return new;
exception
  when others then
    -- دي بتشتغل جوه معاملة تأكيد الفاتورة: أي خطأ هنا بيرجّع تأكيد الفاتورة
    -- كله والكاشير واقف قدام العميل. الإشعار ما يفشّلش البيع أبداً.
    return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_sale_return_cancelled()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_number text;
  v_actor  text;
begin
  if new.status <> 'cancelled' or old.status is not distinct from 'cancelled' then
    return new;
  end if;

  v_number := coalesce(nullif(trim(new.return_number), ''), left(new.id::text, 8));

  select nullif(trim(p.full_name), '')
    into v_actor
    from public.profiles p
   where p.user_id = auth.uid();

  perform public.notify_managers_except(
    p_company_id    => new.company_id,
    p_actor_user_id => auth.uid(),
    p_type          => 'sale_return_cancelled',
    p_severity      => 'warning',
    p_title         => 'إلغاء مرتجع ' || v_number,
    p_body          => coalesce(v_actor, 'مستخدم')
                       || ' لغى مرتجع بمبلغ '
                       || to_char(coalesce(new.total, 0), 'FM999G999G990D00'),
    p_route         => 'sales',
    p_entity_id     => new.id,
    p_dedupe_prefix => 'sale_return_cancel:' || new.id::text
  );

  return new;
exception
  when others then
    return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_send_push()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'net'
AS $function$
declare
  v_key  text;
  v_req  bigint;
  v_demo boolean := coalesce(current_setting('hesaby.demo_seed', true), '') = 'on';
begin
  -- (أ) بيانات الديمو: الإشعار نفسه بيتسجل عادي (عشان الشاشة تشتغل)،
  --     لكن مفيش إرسال. ده اللي كان بيعمل 34 نداء في ثانية.
  if v_demo then
    insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
    values (new.id, new.company_id, new.user_id, 'skipped', 'demo_seed');
    return new;
  end if;

  -- (ب) السر من الـvault. أي فشل هنا ما يوقفش الـinsert.
  begin
    select decrypted_secret
      into v_key
      from vault.decrypted_secrets
     where name = 'push_dispatch_secret'
     order by created_at desc
     limit 1;
  exception
    when others then
      v_key := null;
  end;

  if v_key is null or btrim(v_key) = '' or v_key like 'PUT_%' then
    insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
    values (new.id, new.company_id, new.user_id, 'skipped', 'no_secret');
    return new;
  end if;

  -- (ج) الإرسال نفسه. 30 ثانية بدل 5.
  begin
    v_req := net.http_post(
      url := 'https://emvqitmpdkkuyjzegyxf.supabase.co/functions/v1/send-push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || v_key
      ),
      body := jsonb_build_object(
        'type', 'INSERT',
        'table', 'notifications',
        'schema', 'public',
        'record', to_jsonb(new),
        'old_record', null
      ),
      timeout_milliseconds := 30000
    );

    insert into public.push_dispatch_log (notification_id, company_id, user_id, request_id, state)
    values (new.id, new.company_id, new.user_id, v_req, 'queued');
  exception
    when others then
      insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
      values (new.id, new.company_id, new.user_id, 'error', left(sqlerrm, 300));
  end;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_stock_request_created()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_row     jsonb := to_jsonb(new);
  v_company uuid;
  v_status  text;
  v_items   jsonb;
  v_count   integer;
  v_body    text;
begin
  v_company := nullif(v_row->>'company_id', '')::uuid;
  if v_company is null then
    return new;
  end if;

  -- Only a fresh, still-pending request is news. A row inserted straight into
  -- another status (a backfill, an import) is not something to wake an admin for.
  v_status := coalesce(nullif(v_row->>'status', ''), 'pending');
  if v_status <> 'pending' then
    return new;
  end if;

  v_items := v_row->'items';
  v_count := case
               when v_items is null then 0
               when jsonb_typeof(v_items) = 'array' then jsonb_array_length(v_items)
               else 0
             end;

  v_body := case
              when v_count > 0 then 'طلب المندوب توريد ' || v_count || ' صنف — بانتظار الموافقة.'
              else 'طلب مندوب جديد بانتظار الموافقة.'
            end;

  perform public.notify_company(
    p_company_id => v_company,
    p_type       => 'stock_request',
    p_severity   => 'warning',
    p_title      => 'طلب توريد بضاعة جديد',
    p_body       => v_body,
    p_route      => 'custody-requests',
    p_entity_id  => nullif(v_row->>'id', '')::uuid,
    p_dedupe_key => 'stock_request:' || coalesce(v_row->>'id', '')
  );

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_stock_request_status()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company  uuid;
  v_rep_user uuid;
  v_status   text;
  v_items    integer;
  v_title    text;
  v_body     text;
  v_severity text;
  v_notes    text;
  v_key      text;
begin
  if tg_op <> 'UPDATE' then
    return new;
  end if;

  -- مفيش تغيير حقيقي في الحالة
  if new.status is not distinct from old.status then
    return new;
  end if;

  v_company := new.company_id;
  if v_company is null then
    return new;
  end if;

  v_status := lower(btrim(coalesce(new.status, '')));
  if v_status = '' or v_status = 'pending' then
    return new;   -- رجوع لحالة الانتظار مش خبر للمندوب
  end if;

  -- صاحب الطلب: sales_reps.user_id (نفس العمود اللي Hesaby بيقرأه)
  select r.user_id
    into v_rep_user
    from public.sales_reps r
   where r.id = new.sales_rep_id
     and r.company_id = v_company;

  if v_rep_user is null then
    return new;   -- مندوب مش مربوط بمستخدم: مفيش حد نبعتله
  end if;

  v_items := case
               when new.items is null then 0
               when jsonb_typeof(new.items) = 'array' then jsonb_array_length(new.items)
               else 0
             end;

  if v_status in ('approved', 'accepted', 'confirmed', 'fulfilled', 'done') then
    v_title    := 'تم اعتماد طلب التوريد';
    v_severity := 'info';
    v_body     := case
                    when v_items > 0 then 'اتعمد طلبك لـ ' || v_items || ' صنف.'
                    else 'اتعمد طلب التوريد بتاعك.'
                  end;
  elsif v_status in ('rejected', 'declined', 'refused', 'canceled', 'cancelled') then
    v_title    := 'تم رفض طلب التوريد';
    v_severity := 'warning';
    v_body     := case
                    when v_items > 0 then 'طلبك لـ ' || v_items || ' صنف اترفض.'
                    else 'طلب التوريد بتاعك اترفض.'
                  end;
  else
    v_title    := 'تحديث حالة طلب التوريد';
    v_severity := 'info';
    v_body     := 'الحالة الجديدة: ' || new.status;
  end if;

  v_notes := nullif(btrim(coalesce(new.admin_notes, '')), '');
  if v_notes is not null then
    v_body := v_body || ' ملاحظة الإدارة: ' || left(v_notes, 300);
  end if;

  v_key := 'stock_request_status:' || coalesce(new.id::text, '') || ':' || v_status;

  perform public.notify_user(
    p_company_id => v_company,
    p_user_id    => v_rep_user,
    p_type       => 'stock_request_status',
    p_severity   => v_severity,
    p_title      => v_title,
    p_body       => left(v_body, 900),
    p_route      => 'custody',
    p_entity_id  => new.id,
    p_dedupe_key => v_key
  );

  return new;
exception
  when others then
    return new;   -- الإشعار عمره ما يفشّل تحديث الطلب
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_stock_threshold()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_name    text;
  v_min     numeric(15,4);
  v_qty     numeric(15,4) := new.quantity_on_hand;
  v_key     text;
begin
  select p.name, p.min_stock
    into v_name, v_min
    from public.products p
   where p.id = new.product_id;

  -- No minimum configured: nothing to warn about.
  if v_min is null or v_min <= 0 then
    return new;
  end if;

  if v_qty > v_min then
    return new;
  end if;

  -- Fire on the crossing only, not on every movement that stays below the
  -- minimum. An UPDATE from 2 to 0 crosses from "low" into "empty" and must
  -- still raise the stronger alert.
  if tg_op = 'UPDATE' then
    if v_qty <= 0 then
      if old.quantity_on_hand <= 0 then
        return new;
      end if;
    elsif old.quantity_on_hand <= v_min then
      return new;
    end if;
  end if;

  if v_qty <= 0 then
    v_key := 'out_of_stock:' || new.product_id::text || ':' || to_char(current_date, 'YYYY-MM-DD');
    perform public.notify_roles(
      p_company_id    => new.company_id,
      p_roles         => array['owner', 'manager', 'inventory_clerk'],
      p_type          => 'out_of_stock',
      p_severity      => 'critical',
      p_title         => 'نفد من المخزون: ' || coalesce(v_name, 'صنف'),
      p_body          => 'الرصيد صفر — الحد الأدنى ' || to_char(v_min, 'FM999,999,990.####'),
      p_route         => 'inventory',
      p_entity_id     => new.product_id,
      p_dedupe_prefix => v_key
    );
  else
    v_key := 'low_stock:' || new.product_id::text || ':' || to_char(current_date, 'YYYY-MM-DD');
    perform public.notify_roles(
      p_company_id    => new.company_id,
      p_roles         => array['owner', 'manager', 'inventory_clerk'],
      p_type          => 'low_stock',
      p_severity      => 'warning',
      p_title         => 'مخزون منخفض: ' || coalesce(v_name, 'صنف'),
      p_body          => 'المتبقي ' || to_char(v_qty, 'FM999,999,990.####') ||
                         ' — الحد الأدنى ' || to_char(v_min, 'FM999,999,990.####'),
      p_route         => 'inventory',
      p_entity_id     => new.product_id,
      p_dedupe_prefix => v_key
    );
  end if;

  return new;
exception
  when others then
    -- A notification must never fail the stock movement that caused it.
    return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_stock_transfer_in()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_users   uuid[];
  v_sent    integer := 0;
  v_ref     uuid;
  v_name    text;
  v_key     text;
begin
  -- حركة الدخول بس: التحويل بيتسجل حركتين، والإشعار مرة واحدة.
  if lower(coalesce(new.movement_type, '')) <> 'transfer_in' then
    return new;
  end if;

  if new.warehouse_id is null then
    return new;
  end if;

  -- التحويل نفسه (اللي بيربط الحركتين). لو مش موجود، بنستخدم الحركة نفسها
  -- عشان على الأقل ما يتكررش لنفس المستخدم.
  v_ref := coalesce(new.reference_id, new.id);
  v_key := 'transfer:' || v_ref::text;

  -- مندوبو المخزن المستقبِل، النشطين، من غير اللي سجل الحركة.
  select array_agg(distinct r.user_id)
    into v_users
    from public.sales_reps r
   where r.company_id = new.company_id
     and r.warehouse_id = new.warehouse_id
     and coalesce(r.is_active, true)
     and r.user_id is not null
     and (new.created_by is null or r.user_id is distinct from new.created_by);

  if v_users is not null and array_length(v_users, 1) is not null then
    select p.name into v_name from public.products p where p.id = new.product_id;

    v_sent := public.notify_users(
      p_company_id    => new.company_id,
      p_user_ids      => v_users,
      p_type          => 'stock_transfer_in',
      p_severity      => 'info',
      p_title         => 'وصلت لك بضاعة — تحويل مخزون',
      p_body          => case
                           when v_name is null then 'راجع المخزن لتأكيد الاستلام.'
                           else 'منها: ' || v_name || ' — راجع المخزن لتأكيد الاستلام.'
                         end,
      p_route         => 'inventory',
      p_entity_id     => v_ref,
      p_dedupe_prefix => v_key
    );
  end if;

  -- مفيش مندوب مرتبط بالمخزن: الإشعار يروح للي بيتصرف في المخزون.
  if v_sent = 0 then
    perform public.notify_roles(
      p_company_id    => new.company_id,
      p_roles         => array['owner', 'admin', 'manager', 'inventory_clerk'],
      p_type          => 'stock_transfer_in',
      p_severity      => 'info',
      p_title         => 'وصلت بضاعة لتحويل مخزون',
      p_body          => 'مفيش مندوب مرتبط بالمخزن المستقبِل — راجع المخزن لتأكيد الاستلام.',
      p_route         => 'inventory',
      p_entity_id     => v_ref,
      p_dedupe_prefix => v_key
    );
  end if;

  return new;
exception
  when others then
    -- إشعار ما يفشّلش تسجيل حركة المخزون أبداً.
    return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_subscription_renewals()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count   integer := 0;
  v_today   date;
  v_due     date;
  v_days    integer;
  v_tz      text;
  v_key     text;
  v_title   text;
  v_body    text;
  r         record;
begin
  for r in
    select c.id,
           c.name,
           c.timezone,
           c.subscribed_until,
           c.subscription_end
      from public.companies c
     where coalesce(c.is_lifetime, false) = false
       and coalesce(c.subscribed_until, c.subscription_end) is not null
  loop
    -- كل شركة في بلوك لوحدها: `timezone` عمود نص حر، وشركة واحدة بتوقيت
    -- بايظ (أو أي خطأ غير متوقع) ما توقفش التقرير لباقي الشركات.
    begin
      v_tz := coalesce(nullif(btrim(r.timezone), ''), 'Africa/Cairo');

      -- توقيت الشركة، مش UTC: الساعة ١١ مساءً في القاهرة لسه «النهاردة»،
      -- وUTC لسه في اليوم اللي قبله.
      v_today := (now() at time zone v_tz)::date;
      v_due   := (coalesce(r.subscribed_until, r.subscription_end) at time zone v_tz)::date;
      v_days  := v_due - v_today;

      if v_days > 3 then
        continue;
      end if;

      if v_days < 0 then
        -- الشركة منتهية من زمان: إشعار واحد لكل تاريخ انتهاء، مش كل يوم.
        -- والحد الأدنى -30 يوم عشان أول تشغيل ما يبعتش لكل المتوقفين القدام
        -- مرة واحدة.
        if v_days < -30 then
          continue;
        end if;
        v_title := 'اشتراكك انتهى';
        v_body  := 'الاشتراك انتهى يوم ' || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':expired:' || to_char(v_due, 'YYYY-MM-DD');
      elsif v_days = 0 then
        v_title := 'اشتراكك بينتهي النهاردة';
        v_body  := 'الاشتراك بينتهي يوم ' || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':0:' || to_char(v_today, 'YYYY-MM-DD');
      elsif v_days = 3 then
        v_title := 'اشتراكك بيتجدد بعد 3 أيام';
        v_body  := 'الاشتراك بينتهي يوم ' || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':3:' || to_char(v_today, 'YYYY-MM-DD');
      else
        -- فاضل يوم أو يومين: مفيش إشعار.
        continue;
      end if;

      v_count := v_count + public.notify_roles(
        p_company_id    => r.id,
        p_roles         => array['owner'],
        p_type          => 'subscription_renewal',
        p_severity      => case when v_days <= 0 then 'critical' else 'warning' end,
        p_title         => v_title,
        p_body          => v_body,
        p_route         => 'subscription',
        p_entity_id     => r.id,
        p_dedupe_prefix => v_key
      );
    exception
      when others then
        continue;
    end;
  end loop;

  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_user(p_company_id uuid, p_user_id uuid, p_type text, p_severity text, p_title text, p_body text DEFAULT NULL::text, p_route text DEFAULT NULL::text, p_entity_id uuid DEFAULT NULL::uuid, p_dedupe_key text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id uuid;
begin
  if p_user_id is null then
    return null;
  end if;

  insert into public.notifications (
    company_id, user_id, type, severity, title, body, route, entity_id, dedupe_key
  ) values (
    p_company_id,
    p_user_id,
    p_type,
    coalesce(nullif(trim(p_severity), ''), 'info'),
    p_title,
    p_body,
    p_route,
    p_entity_id,
    p_dedupe_key
  )
  on conflict (company_id, dedupe_key) where dedupe_key is not null do nothing
  returning id into v_id;

  return v_id;   -- NULL معناها: نفس الـdedupe_key موجود بالفعل
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.notify_users(p_company_id uuid, p_user_ids uuid[], p_type text, p_severity text, p_title text, p_body text DEFAULT NULL::text, p_route text DEFAULT NULL::text, p_entity_id uuid DEFAULT NULL::uuid, p_dedupe_prefix text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count integer := 0;
  v_user  uuid;
begin
  if p_company_id is null or p_user_ids is null then
    return 0;
  end if;

  for v_user in
    select distinct u from unnest(p_user_ids) as u where u is not null
  loop
    perform public.notify_user(
      p_company_id => p_company_id,
      p_user_id    => v_user,
      p_type       => p_type,
      p_severity   => p_severity,
      p_title      => p_title,
      p_body       => p_body,
      p_route      => p_route,
      p_entity_id  => p_entity_id,
      p_dedupe_key => case
                        when p_dedupe_prefix is null then null
                        else p_dedupe_prefix || ':' || v_user::text
                      end
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.payroll_totals(p_company_id uuid, p_month date)
 RETURNS TABLE(salaries_count bigint, net_total numeric, paid_total numeric, unpaid_total numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_month date := date_trunc('month', p_month)::date;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      count(*)::bigint,
      coalesce(sum(s.net_amount), 0),
      coalesce(sum(s.net_amount) filter (where s.paid_at is not null), 0),
      coalesce(sum(s.net_amount) filter (where s.paid_at is null), 0)
    from public.employee_salaries s
    where s.company_id = p_company_id
      and s.salary_month = v_month;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.pg_apply_template(p_template text, p_config jsonb, p_secrets jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_out text := coalesce(p_template, '');
  v_key text;
begin
  for v_key in select jsonb_object_keys(coalesce(p_config, '{}'::jsonb)) loop
    v_out := replace(v_out, '{{config:' || v_key || '}}', coalesce(p_config ->> v_key, ''));
  end loop;
  for v_key in select jsonb_object_keys(coalesce(p_secrets, '{}'::jsonb)) loop
    v_out := replace(v_out, '{{secret:' || v_key || '}}', coalesce(p_secrets ->> v_key, ''));
  end loop;
  return v_out;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.plan_limit_message(p_company_id uuid, p_kind text, p_limit integer, p_usage integer)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_col       text;
  v_unit      text;
  v_unit_one  text;
  v_plan      text;
  v_plan_id   uuid;
  v_prefix    text;
  v_next_plan text;
  v_next_lim  integer;
  v_head      text;
  v_tail      text;
begin
  v_col := case p_kind
             when 'users' then 'max_users'   when 'branches' then 'max_branches'
             when 'reps'  then 'max_reps'    when 'products' then 'max_products'
             when 'devices' then 'max_devices'
           end;
  v_unit := case p_kind
              when 'users' then 'مستخدمين' when 'branches' then 'فروع'
              when 'reps'  then 'مناديب'   when 'products' then 'منتجات'
              when 'devices' then 'أجهزة'
            end;
  v_unit_one := case p_kind
                  when 'users' then 'مستخدمًا' when 'branches' then 'فرعًا'
                  when 'reps'  then 'مندوبًا'  when 'products' then 'منتجًا'
                  when 'devices' then 'جهازًا'
                end;

  select sp.id, split_part(sp.label, ' — ', 1)
    into v_plan_id, v_plan
    from public.companies c
    join public.subscription_plans sp
      on (sp.id::text = c.plan_id or sp.name = c.plan_id)
   where c.id = p_company_id
   limit 1;

  if v_plan_id is null then
    select sp.id, split_part(sp.label, ' — ', 1)
      into v_plan_id, v_plan
      from public.companies c
      join public.subscription_plans sp on (sp.tier = c.plan_id)
     where c.id = p_company_id
       and sp.is_active
     order by sp.sort_order asc
     limit 1;
  end if;

  v_prefix := case when v_plan is null then 'الباقة الحالية' else 'باقة ' || v_plan end;

  select split_part(sp.label, ' — ', 1),
         (to_jsonb(sp) ->> v_col)::int
    into v_next_plan, v_next_lim
    from public.subscription_plans sp
   where sp.is_active
     and (v_plan_id is null or sp.id <> v_plan_id)
     and (to_jsonb(sp) ->> v_col) is not null
     and (to_jsonb(sp) ->> v_col)::int > greatest(p_limit, p_usage)
   order by (to_jsonb(sp) ->> v_col)::int asc,
            case when sp.duration_days = 30 then 0 else 1 end,
            sp.sort_order asc
   limit 1;

  if p_limit = 0 then
    v_head := format('%s لا تشمل %s.', v_prefix, v_unit);
  else
    v_head := format('%s تسمح بحد أقصى %s، ولديك %s بالفعل.',
                     v_prefix,
                     public.plan_limit_unit(p_kind, p_limit),
                     p_usage);
  end if;

  if v_next_plan is not null then
    v_tail := format(' الترقية إلى %s ترفع الحد إلى %s',
                     v_next_plan,
                     public.plan_limit_unit(p_kind, v_next_lim));
    if p_limit > 0 then
      v_tail := v_tail || format('، أو احذف %s لتوفير مكان.', v_unit_one);
    else
      v_tail := v_tail || '.';
    end if;
  elsif p_limit > 0 then
    v_tail := format(' احذف %s لتوفير مكان.', v_unit_one);
  else
    v_tail := '';
  end if;

  return v_head || v_tail;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.plan_limit_unit(p_kind text, p_n integer)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
           when p_n is null then null
           when p_n = 1 then case p_kind
             when 'users' then 'مستخدم واحد'   when 'branches' then 'فرع واحد'
             when 'reps'  then 'مندوب واحد'    when 'products' then 'منتج واحد'
             when 'devices' then 'جهاز واحد' end
           when p_n between 2 and 10 then p_n || ' ' || case p_kind
             when 'users' then 'مستخدمين'       when 'branches' then 'فروع'
             when 'reps'  then 'مناديب'         when 'products' then 'منتجات'
             when 'devices' then 'أجهزة' end
           when p_n between 11 and 99 then p_n || ' ' || case p_kind
             when 'users' then 'مستخدمًا'       when 'branches' then 'فرعًا'
             when 'reps'  then 'مندوبًا'        when 'products' then 'منتجًا'
             when 'devices' then 'جهازًا' end
           else p_n || ' ' || case p_kind
             when 'users' then 'مستخدم'         when 'branches' then 'فرع'
             when 'reps'  then 'مندوب'          when 'products' then 'منتج'
             when 'devices' then 'جهاز' end
         end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.prevent_unpay_paid_salary()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.paid_at is not null then
      raise exception 'لا يمكن حذف راتب مدفوع. أعد الراتب إلى مسودة أولًا.'
        using errcode = '23514';
    end if;
    return old;
  end if;

  if tg_op = 'UPDATE' then
    if old.paid_at is not null and new.paid_at is null then
      raise exception 'لا يمكن إلغاء دفع راتب. أنشئ سجلًا تصحيحيًا بدلًا من ذلك.'
        using errcode = '23514';
    end if;
    return new;
  end if;

  return coalesce(new, old);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.promote_platform_admin(p_email text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count int;
begin
  with target as (
    select id
      from auth.users
     where lower(email) = lower(p_email)
     limit 1
  )
  update public.profiles p
     set is_platform_admin = true
    from target t
   where p.user_id = t.id;

  get diagnostics v_count = row_count;

  if v_count = 0 then
    raise notice
      'promote_platform_admin: no user found with email % (has the user signed up yet?)',
      p_email;
  else
    raise notice
      'promote_platform_admin: % profile(s) flagged for email %',
      v_count, p_email;
  end if;

  return v_count;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.push_badge_count(p_user_id uuid, p_company_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select count(*)::integer
    from public.notifications n
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = p_user_id)
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = p_user_id
     );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.push_dispatch_reconcile()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'net'
AS $function$
declare
  v_n int;
begin
  with upd as (
    update public.push_dispatch_log l
       set status_code = r.status_code,
           response    = case
                           when r.content is null or btrim(r.content) = '' then null
                           else r.content::jsonb
                         end,
           state       = case
                           when r.timed_out then 'timeout'
                           when r.status_code is null then 'error'
                           when r.status_code between 200 and 299 then 'ok'
                           else 'http_error'
                         end,
           reason      = coalesce(r.error_msg, l.reason),
           updated_at  = now()
      from net._http_response r
     where l.request_id = r.id
       and l.state = 'queued'
    returning 1
  )
  select count(*) into v_n from upd;

  return v_n;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.push_verify_token(p_token text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_secret text;
begin
  if p_token is null or btrim(p_token) = '' then
    return false;
  end if;

  select decrypted_secret
    into v_secret
    from vault.decrypted_secrets
   where name = 'push_dispatch_secret'
   order by created_at desc
   limit 1;

  if v_secret is null or btrim(v_secret) = '' then
    return false;
  end if;

  return btrim(p_token) = btrim(v_secret);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.rebuild_inventory_balances(p_company_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
declare
  v_branch  uuid;
  v_product uuid;
  v_qty     numeric := 0;
  v_avg     numeric := 0;
  v_in_cost numeric;
  v_new_qty numeric;
  v_rec     record;
  v_rows    int := 0;
begin
  delete from public.inventory_balances where company_id = p_company_id;

  for v_rec in
    select m.branch_id, m.product_id, m.quantity, m.unit_cost
      from public.stock_movements m
      left join public.warehouses w on w.id = m.warehouse_id
     where m.company_id = p_company_id
       and coalesce(w.kind, '') <> 'rep_custody'
     order by m.branch_id, m.product_id, m.created_at nulls last, m.id
  loop
    if v_branch is distinct from v_rec.branch_id
       or v_product is distinct from v_rec.product_id then
      if v_product is not null then
        insert into public.inventory_balances
          (company_id, branch_id, product_id, quantity_on_hand, average_cost,
           last_movement_at)
        values (p_company_id, v_branch, v_product, v_qty, v_avg, now());
      end if;
      v_branch  := v_rec.branch_id;
      v_product := v_rec.product_id;
      v_qty     := 0;
      v_avg     := 0;
    end if;

    if v_rec.quantity < 0 then
      -- الخروج: المتوسط ثابت. التقريب 4 خانات زي عمود numeric(15,4) في
      -- inventory_balances — من غيره النتيجة بتفرق في آخر خانة.
      v_qty := round(v_qty + v_rec.quantity, 4);
    else
      v_in_cost := coalesce(v_rec.unit_cost, nullif(v_avg, 0), 0);
      v_new_qty := v_qty + v_rec.quantity;
      v_avg := case when v_new_qty = 0 then 0
                    else round((v_qty * v_avg + v_rec.quantity * v_in_cost)
                               / v_new_qty, 4)
               end;
      v_qty := round(v_new_qty, 4);
    end if;

    v_rows := v_rows + 1;
  end loop;

  if v_product is not null then
    insert into public.inventory_balances
      (company_id, branch_id, product_id, quantity_on_hand, average_cost,
       last_movement_at)
    values (p_company_id, v_branch, v_product, v_qty, v_avg, now());
  end if;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.recompute_purchase_totals()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_purchase_id uuid;
  v_subtotal    numeric(15,4);
begin
  if tg_op = 'DELETE' then
    v_purchase_id := old.purchase_id;
  else
    v_purchase_id := new.purchase_id;
  end if;

  select coalesce(sum(line_total), 0)
    into v_subtotal
    from public.purchase_items
   where purchase_id = v_purchase_id;

  update public.purchases
     set subtotal = v_subtotal
   where id = v_purchase_id;

  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.recompute_sale_balance_snapshot(p_sale_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_sale         public.sales%rowtype;
  v_prev         numeric;
  v_legs         numeric;
  v_balance_paid numeric;
  v_fig          record;
  v_created_here text;
begin
  select * into v_sale from public.sales where id = p_sale_id;
  if v_sale.id is null
     or v_sale.status <> 'confirmed'
     or v_sale.customer_id is null then
    return;
  end if;

  -- الرصيد السابق: نفس مصادر 150111 بالحرف (مبيعات + دفعات عملاء + مرتجعات
  -- إشعار دائن + تعديلات رصيد)، مع استبعاد دفعة الرصيد بتاعة الفاتورة دي نفسها
  -- عشان ما تتحسبش مرتين (مرة في الرصيد السابق ومرة في المدفوع).
  select coalesce(sum(x.effect), 0)
    into v_prev
    from (
      select (s.total - s.paid_amount)::numeric as effect
        from public.sales s
       where s.customer_id = v_sale.customer_id
         and s.status = 'confirmed'
         and s.sale_date < v_sale.sale_date
      union all
      select (-p.amount)::numeric
        from public.customer_payments p
       where p.customer_id = v_sale.customer_id
         and p.created_at < v_sale.sale_date
         and (v_sale.client_uuid is null
              or p.client_uuid is distinct from v_sale.client_uuid)
      union all
      select (-r.total)::numeric
        from public.sale_returns r
       where r.customer_id = v_sale.customer_id
         and r.status = 'confirmed'
         and r.refund_method = 'credit_note'
         and r.return_date::timestamptz < v_sale.sale_date
      union all
      select (a.amount)::numeric
        from public.customer_balance_adjustments a
       where a.customer_id = v_sale.customer_id
         and a.created_at < v_sale.sale_date
    ) x;

  select coalesce(sum(sp.amount), 0)
    into v_legs
    from public.sale_payments sp
   where sp.sale_id = p_sale_id;
  -- فاتورة قديمة اتدفعت من غير أرجل: paid_amount هو المصدر.
  if v_legs = 0 then
    v_legs := coalesce(v_sale.paid_amount, 0);
  end if;

  -- سداد الرصيد القديم اللي اتسجل كدفعة مستقلة لنفس البيعة (نفس client_uuid).
  select coalesce(sum(cp.amount), 0)
    into v_balance_paid
    from public.customer_payments cp
   where v_sale.client_uuid is not null
     and cp.client_uuid = v_sale.client_uuid;

  select * into v_fig
    from public.sale_snapshot_figures(v_prev, v_sale.total, v_legs, v_balance_paid);

  -- aa_sales_permission_guard (BEFORE INSERT OR UPDATE على sales) بيعتبر أي
  -- تحديث من غير تغيير حالة «تعديل فاتورة» وبيطلب sales.edit — إلا لو الإعداد
  -- app.sale_created_here مضبوط على رقم نفس الفاتورة، وده اللي بيحصل جوه معاملة
  -- إنشاء البيعة. تحديث الـsnapshot هنا جزء من حياة البيعة نفسها، وبيحصل كمان
  -- في معاملة تانية (لما دفعة الرصيد تدخل بعد التأكيد بثانية)، فبنضبط الإعداد
  -- بنفس الصيغة اللي المنصة بتستخدمها وبعدين بنرجّعه زي ما كان عشان ما يفضلش
  -- مفتوح لباقي المعاملة.
  --
  -- الباب مقفول: الدالة SECURITY DEFINER ومسحوبة من authenticated/anon، فمفيش
  -- عميل يقدر يناديها ويكتب الإعداد ده بنفسه.
  v_created_here := coalesce(current_setting('app.sale_created_here', true), '');
  begin
    perform set_config('app.sale_created_here', p_sale_id::text, true);
    update public.sales
       set previous_balance   = v_fig.previous_balance,
           total_required     = v_fig.total_required,
           paid_at_sale       = v_fig.paid_at_sale,
           new_balance        = v_fig.new_balance,
           balance_snapshot_at = coalesce(balance_snapshot_at, now())
     where id = p_sale_id;
  exception
    when others then
      perform set_config('app.sale_created_here', v_created_here, true);
      raise;
  end;
  perform set_config('app.sale_created_here', v_created_here, true);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.recompute_sale_return_totals()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_return_id      uuid;
  v_sale_id        uuid;
  v_subtotal       numeric(15,4);
  v_sale_subtotal  numeric(15,4);
  v_sale_discount  numeric(15,4);
  v_sale_tax       numeric(15,4);
  v_discount       numeric(15,4) := 0;
  v_tax            numeric(15,4) := 0;
begin
  v_return_id := coalesce(new.return_id, old.return_id);

  select coalesce(sum(line_total), 0)
    into v_subtotal
    from public.sale_return_items
   where return_id = v_return_id;

  select sale_id
    into v_sale_id
    from public.sale_returns
   where id = v_return_id;

  -- A standalone return has no invoice to take a share of: discount and VAT
  -- stay zero, exactly as before.
  if v_sale_id is not null then
    select s.subtotal, s.discount, s.tax_amount
      into v_sale_subtotal, v_sale_discount, v_sale_tax
      from public.sales s
     where s.id = v_sale_id;

    if coalesce(v_sale_subtotal, 0) > 0 then
      -- The returned lines' gross value as a fraction of the invoice's gross
      -- subtotal decides the share of both the invoice discount and the
      -- invoice VAT. Line share = line_total / subtotal; net = share x
      -- (subtotal - discount); VAT = net x (tax / (subtotal - discount)),
      -- which is the same as share x tax.
      v_discount := round(
        coalesce(v_sale_discount, 0) * (v_subtotal / v_sale_subtotal), 4
      );
      v_tax := round(
        coalesce(v_sale_tax, 0) * (v_subtotal / v_sale_subtotal), 4
      );
    end if;
  end if;

  update public.sale_returns
     set subtotal   = v_subtotal,
         discount   = v_discount,
         tax_amount = v_tax,
         total      = greatest(v_subtotal - v_discount + v_tax, 0)
   where id = v_return_id;

  return coalesce(new, old);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.recompute_sale_totals()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sale_id  uuid;
  v_subtotal numeric(15,4);
  v_current  numeric(15,4);
begin
  if tg_op = 'DELETE' then
    v_sale_id := old.sale_id;
  else
    v_sale_id := new.sale_id;
  end if;

  select coalesce(sum(line_total), 0) into v_subtotal
    from public.sale_items
   where sale_id = v_sale_id;

  select subtotal into v_current from public.sales where id = v_sale_id;

  -- نفس القيمة؟ مفيش داعي نكتب على صف الفاتورة (ولا نطلق تريجراتها).
  if v_current is distinct from v_subtotal then
    update public.sales set subtotal = v_subtotal where id = v_sale_id;
  end if;

  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.refresh_sale_snapshot_after_balance_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_sale_id uuid;
begin
  if new.client_uuid is null then
    return new;
  end if;

  for v_sale_id in
    select s.id
      from public.sales s
     where s.company_id = new.company_id
       and s.client_uuid = new.client_uuid
       and s.status = 'confirmed'
       and s.balance_snapshot_at is not null
  loop
    begin
      perform public.recompute_sale_balance_snapshot(v_sale_id);
    exception
      when others then
        raise warning
          'refresh_sale_snapshot_after_balance_payment: فشل للفاتورة % (SQLSTATE %): %',
          v_sale_id, sqlstate, sqlerrm;
    end;
  end loop;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.register_device(p_company_id uuid, p_device_key text, p_platform text DEFAULT 'unknown'::text, p_app text DEFAULT 'hesaby'::text, p_label text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user    uuid := auth.uid();
  v_limit   integer;
  v_usage   integer;
  v_device  public.company_devices%rowtype;
  v_message text;
begin
  if v_user is null then
    raise exception 'PERMISSION_DENIED: تسجيل الجهاز محتاج مستخدم مسجّل'
      using errcode = '42501';
  end if;
  if p_device_key is null or length(btrim(p_device_key)) < 8 then
    raise exception 'VALIDATION_FAILED: device_key مطلوب (8 حروف على الأقل)'
      using errcode = '22023';
  end if;
  if not (public.is_company_member(p_company_id) or public.is_platform_admin()) then
    raise exception 'PERMISSION_DENIED: المستخدم مش عضو في الشركة'
      using errcode = '42501';
  end if;
  perform 1 from public.companies where id = p_company_id for update;
  select * into v_device
    from public.company_devices
   where company_id = p_company_id and device_key = p_device_key;
  v_limit := public.company_plan_limit(p_company_id, 'devices');
  v_usage := public.company_usage(p_company_id, 'devices');
  if v_device.id is not null and v_device.removed_at is null then
    update public.company_devices
       set last_seen_at = now(),
           last_user_id = v_user,
           label        = coalesce(p_label, label),
           platform     = coalesce(nullif(p_platform, ''), platform),
           app          = coalesce(nullif(p_app, ''), app),
           updated_at   = now()
     where id = v_device.id;
    return jsonb_build_object(
      'allowed', true, 'device_id', v_device.id, 'reactivated', false,
      'usage', v_usage, 'limit', v_limit
    );
  end if;
  if v_limit is not null and v_usage >= v_limit then
    v_message := public.plan_limit_message(p_company_id, 'devices', v_limit, v_usage);
    return jsonb_build_object(
      'allowed', false, 'reason', 'device_limit',
      'device_id', v_device.id, 'reactivated', false,
      'usage', v_usage, 'limit', v_limit, 'message', v_message
    );
  end if;
  if v_device.id is not null then
    update public.company_devices
       set removed_at   = null,
           removed_by   = null,
           last_seen_at = now(),
           last_user_id = v_user,
           label        = coalesce(p_label, label),
           updated_at   = now()
     where id = v_device.id;
    return jsonb_build_object(
      'allowed', true, 'device_id', v_device.id, 'reactivated', true,
      'usage', v_usage + 1, 'limit', v_limit
    );
  end if;
  insert into public.company_devices (
    company_id, device_key, label, platform, app, first_user_id, last_user_id
  ) values (
    p_company_id, btrim(p_device_key), p_label,
    coalesce(nullif(p_platform, ''), 'unknown'),
    coalesce(nullif(p_app, ''), 'hesaby'),
    v_user, v_user
  )
  returning * into v_device;
  return jsonb_build_object(
    'allowed', true, 'device_id', v_device.id, 'reactivated', false,
    'usage', v_usage + 1, 'limit', v_limit
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.register_device(p_device_key text, p_platform text DEFAULT NULL::text, p_app text DEFAULT NULL::text, p_app_version text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user    uuid := auth.uid();
  v_limit   int;
  v_count   int;
  v_device  public.user_devices;
  v_blocked boolean;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_device_key is null or length(trim(p_device_key)) < 8 then
    raise exception 'device key required' using errcode = '22023';
  end if;

  select coalesce((value #>> '{}')::int, 3) into v_limit
    from public.platform_settings where key = 'devices.max_per_user';
  v_limit := coalesce(v_limit, 3);

  -- حساب الديمو واحد بيتشارك فيه كل الزوار، فأي سقف ثابت بيقفله.
  -- الحد بيتشال له بس؛ `platform_settings` لكل المستخدمين زي ما هي.
  if exists (
       select 1 from auth.users u
        where u.id = v_user
          and u.email = 'demo@hesaby.app'
     ) then
    v_limit := null;
  end if;

  select * into v_device
    from public.user_devices
   where user_id = v_user and device_key = p_device_key;

  if v_device.id is not null and v_device.is_blocked then
    raise exception 'device_blocked' using errcode = '42501';
  end if;

  if v_device.id is null and v_limit is not null then
    select count(*) into v_count
      from public.user_devices
     where user_id = v_user and not is_blocked;

    if v_count >= v_limit then
      raise exception 'device_limit_reached: % أجهزة مسجلة والحد %', v_count, v_limit
        using errcode = '42501';
    end if;
  end if;

  insert into public.user_devices (user_id, device_key, platform, app, app_version, last_seen_at, last_ip)
  values (
    v_user, p_device_key, p_platform, p_app, p_app_version, now(),
    public.request_header('x-forwarded-for')::inet
  )
  on conflict (user_id, device_key) do update
    set last_seen_at = now(),
        app_version  = coalesce(excluded.app_version, public.user_devices.app_version),
        platform     = coalesce(excluded.platform, public.user_devices.platform),
        app          = coalesce(excluded.app, public.user_devices.app),
        last_ip      = coalesce(excluded.last_ip, public.user_devices.last_ip)
  returning * into v_device;

  return jsonb_build_object(
    'device_id', v_device.id,
    'blocked',   v_device.is_blocked,
    'limit',     v_limit
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.register_device_token(p_token text, p_platform text, p_app text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_token text := btrim(coalesce(p_token, ''));
  v_moved integer := 0;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  if v_token = '' then
    raise exception 'Empty token' using errcode = '22023';
  end if;
  if p_platform not in ('web', 'android') then
    raise exception 'Invalid platform: %', p_platform using errcode = '22023';
  end if;
  if p_app not in ('hesaby', 'rep') then
    raise exception 'Invalid app: %', p_app using errcode = '22023';
  end if;

  -- التسليم: صف بنفس التوكن لحساب تاني بيتشال، والتوكن بيتسجل للحالي.
  delete from public.device_tokens
  where token = v_token
    and user_id <> v_uid;
  get diagnostics v_moved = row_count;

  insert into public.device_tokens (user_id, token, platform, app, last_seen_at)
  values (v_uid, v_token, p_platform, p_app, now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        app = excluded.app,
        last_seen_at = now();

  return jsonb_build_object('ok', true, 'moved', v_moved);
end
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.remove_rep_visit_plan(p_plan_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  update public.rep_visit_plan pl
     set status = 'cancelled',
         updated_at = now()
   where pl.id = p_plan_id
     and exists (
       select 1 from public.sales_reps sr
        where sr.id = pl.sales_rep_id
          and sr.company_id = pl.company_id
          and (sr.user_id = auth.uid()
               or public.has_company_role(pl.company_id,
                                          array['owner','admin','manager']))
     );

  if not found then
    raise exception 'Plan row % not found for this user', p_plan_id
      using errcode = '42501';
  end if;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.rep_pos_catalogue_source(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rep  uuid;
  v_wh   uuid;
  v_kind text;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select sr.id, sr.warehouse_id
    into v_rep, v_wh
    from public.sales_reps sr
   where sr.id = public.current_sales_rep_id(p_company_id);

  if v_rep is not null and v_wh is null then
    select w.id into v_wh
      from public.warehouses w
     where w.company_id = p_company_id
       and w.sales_rep_id = v_rep
       and w.kind = 'rep_custody'
       and w.is_active is not false
     order by w.id
     limit 1;
  end if;

  if v_wh is not null then
    select w.kind into v_kind from public.warehouses w where w.id = v_wh;
  end if;

  if v_wh is null or v_kind is distinct from 'rep_custody' then
    return 'branch';
  end if;

  return 'custody';
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.rep_target_value(p_company_id uuid, p_sales_rep_id uuid, p_rep_id uuid, p_kind text, p_month date)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with own as (
    select amount, rate
    from public.rep_target_settings
    where company_id = p_company_id
      and kind = p_kind
      and sales_rep_id is not distinct from p_sales_rep_id
      and effective_from <= date_trunc('month', p_month)::date
    order by effective_from desc
    limit 1
  ),
  company_default as (
    select amount, rate
    from public.rep_target_settings
    where company_id = p_company_id
      and kind = p_kind
      and sales_rep_id is null
      and effective_from <= date_trunc('month', p_month)::date
    order by effective_from desc
    limit 1
  ),
  legacy as (
    select target, commission from public.reps where id = p_rep_id
  )
  select case p_kind
    when 'monthly_target' then
      coalesce(
        (select amount from own),
        (select amount from company_default),
        (select target from legacy)
      )
    else
      coalesce(
        (select rate from own),
        (select rate from company_default),
        (select commission from legacy)
      )
  end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_dead_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_cutoff timestamp with time zone DEFAULT NULL::timestamp with time zone, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, stock_value numeric, last_sold_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with q as (
    select ws.product_id, sum(ws.quantity_on_hand) as qty
      from public.warehouse_balances ws
     where p_warehouse_id is not null
       and ws.company_id = p_company_id
       and ws.warehouse_id = p_warehouse_id
     group by ws.product_id
    union all
    select ib.product_id, sum(ib.quantity_on_hand) as qty
      from public.inventory_balances ib
     where p_warehouse_id is null
       and ib.company_id = p_company_id
       and ib.quantity_on_hand > 0
       and (p_branch_id is null or ib.branch_id = p_branch_id)
     group by ib.product_id
  ),
  cost as (
    select x.product_id,
           case when sum(x.quantity_on_hand) > 0
                then sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) / sum(x.quantity_on_hand)
                else 0 end as avg_cost
      from public.inventory_balances x
     where x.company_id = p_company_id
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  b as (
    select q.product_id, q.qty, q.qty * coalesce(c.avg_cost, 0) as val
      from q q
      left join cost c on c.product_id = q.product_id
     where q.qty > 0
  ),
  last_sold as (
    select i.product_id, max(s.sale_date) as sold_at
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
     group by i.product_id
  )
  select b.product_id,
         b.qty,
         b.val,
         ls.sold_at
    from b
    left join last_sold ls on ls.product_id = b.product_id
   where p_cutoff is null
      or ls.sold_at is null
      or ls.sold_at < p_cutoff
   order by b.val desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_error(p_fingerprint text, p_message text, p_kind text DEFAULT NULL::text, p_severity text DEFAULT 'error'::text, p_screen text DEFAULT NULL::text, p_stack text DEFAULT NULL::text, p_app text DEFAULT NULL::text, p_app_version text DEFAULT NULL::text, p_platform text DEFAULT NULL::text, p_company_id uuid DEFAULT NULL::uuid, p_context jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user  uuid := auth.uid();
  v_hour  int;
  v_group public.error_groups;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_fingerprint is null or length(p_fingerprint) < 8 then
    raise exception 'fingerprint required' using errcode = '22023';
  end if;

  -- سقف 300 حدث في الساعة لكل مستخدم: حماية من حلقة أخطاء تغرق القاعدة
  select count(*) into v_hour
    from public.error_samples
   where user_id = v_user and occurred_at > now() - interval '1 hour';
  if v_hour >= 300 then
    return;
  end if;

  insert into public.error_groups (
    fingerprint, app, kind, severity, message, screen, company_id
  ) values (
    p_fingerprint, p_app, p_kind, coalesce(p_severity, 'error'), p_message, p_screen, p_company_id
  )
  on conflict (fingerprint) do update
    set last_seen   = now(),
        occurrences = public.error_groups.occurrences + 1,
        severity    = coalesce(excluded.severity, public.error_groups.severity),
        status      = case when public.error_groups.status = 'resolved' then 'open'
                           else public.error_groups.status end
  returning * into v_group;

  insert into public.error_samples (
    fingerprint, app_version, platform, user_id, company_id, stack, context
  ) values (
    p_fingerprint, p_app_version, p_platform, v_user, p_company_id, p_stack, p_context
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_expenses_summary(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(expense_month date, total_amount numeric, expense_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  select date_trunc('month', x.expense_date)::date,
         sum(x.amount),
         count(*)::integer
    from public.expenses x
   where x.company_id = p_company_id
     and (p_from is null or x.expense_date >= p_from::date)
     and (p_to   is null or x.expense_date <= p_to::date)
   group by 1
   order by 1;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_low_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, product_name text, quantity_on_hand numeric, min_stock numeric, deficit numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id, sum(x.quantity_on_hand) as qty
      from (
        select ws.product_id, ws.quantity_on_hand
          from public.warehouse_balances ws
         where p_warehouse_id is not null
           and ws.company_id = p_company_id
           and ws.warehouse_id = p_warehouse_id
        union all
        select ib.product_id, ib.quantity_on_hand
          from public.inventory_balances ib
         where p_warehouse_id is null
           and ib.company_id = p_company_id
           and ib.quantity_on_hand > 0
           and (p_branch_id is null or ib.branch_id = p_branch_id)
      ) x
     group by x.product_id
  ),
  moved as (
    -- الأصناف اللي دخلت المخزن فعلًا يوم من الأيام.
    select distinct m.product_id
      from public.stock_movements m
     where m.company_id = p_company_id
       and (p_branch_id is null or m.branch_id = p_branch_id)
  )
  select p.id,
         p.name,
         coalesce(b.qty, 0),
         coalesce(p.min_stock, 0),
         coalesce(p.min_stock, 0) - coalesce(b.qty, 0)
    from public.products p
    left join b on b.product_id = p.id
   where p.company_id = p_company_id
     and coalesce(p.is_active, true)
     and (
       -- (أ) تحت الحد الأدنى المسجّل
       (p.min_stock is not null
        and p.min_stock > 0
        and coalesce(b.qty, 0) <= p.min_stock)
       -- (ب) نفد بعد ما كان متخزن
       or (coalesce(b.qty, 0) <= 0
           and exists (select 1 from moved mv where mv.product_id = p.id))
     )
   order by coalesce(p.min_stock, 0) - coalesce(b.qty, 0) desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_payables(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(supplier_id uuid, invoice_count integer, total_purchases numeric, total_paid numeric, total_returned numeric, total_due numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_to timestamptz := coalesce(p_to, now());
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with linked as (            -- كل الدفعات المربوطة بفاتورة، مجمّعة على الفاتورة
    select sp.purchase_id, sum(sp.amount) as amount
      from public.supplier_payments sp
     where sp.company_id = p_company_id
       and sp.purchase_id is not null
     group by sp.purchase_id
  ),
  per_purchase as (           -- المدفوع على الفاتورة = الأعلى بين paid_amount والمربوط
    select p.supplier_id,
           p.purchase_date,
           p.total,
           greatest(coalesce(p.paid_amount, 0), coalesce(l.amount, 0)) as paid
      from public.purchases p
      left join linked l on l.purchase_id = p.id
     where p.company_id = p_company_id
       and p.status = 'confirmed'
       and p.supplier_id is not null
  ),
  pu as (                     -- للفترة المعروضة
    select pp.supplier_id, count(*) as cnt, sum(pp.total) as purchases
      from per_purchase pp
     where (p_from is null or pp.purchase_date >= p_from::date)
       and pp.purchase_date <= v_to::date
     group by pp.supplier_id
  ),
  paid_period as (
    select pp.supplier_id, sum(pp.paid) as paid
      from per_purchase pp
     where (p_from is null or pp.purchase_date >= p_from::date)
       and pp.purchase_date <= v_to::date
     group by pp.supplier_id
  ),
  standalone_period as (
    select sp.supplier_id, sum(sp.amount) as amount
      from public.supplier_payments sp
     where sp.company_id = p_company_id
       and sp.purchase_id is null
       and (p_from is null or sp.payment_date >= p_from::date)
       and sp.payment_date <= v_to::date
     group by sp.supplier_id
  ),
  ret_period as (
    select r.supplier_id, sum(r.total) as returns
      from public.purchase_returns r
     where r.company_id = p_company_id
       and r.status = 'confirmed'
       and r.supplier_id is not null
       and (p_from is null or r.return_date >= p_from::date)
       and r.return_date <= v_to::date
     group by r.supplier_id
  ),
  -- تراكمي من بداية الشركة: الرصيد مش بيتفلتر بالفترة.
  all_purchases as (
    select pp.supplier_id,
           sum(pp.total) as total,
           sum(pp.paid)  as paid
      from per_purchase pp
     group by pp.supplier_id
  ),
  all_standalone as (
    select sp.supplier_id, sum(sp.amount) as amount
      from public.supplier_payments sp
     where sp.company_id = p_company_id
       and sp.purchase_id is null
     group by sp.supplier_id
  ),
  all_returns as (
    select r.supplier_id, sum(r.total) as returns
      from public.purchase_returns r
     where r.company_id = p_company_id
       and r.status = 'confirmed'
       and r.supplier_id is not null
     group by r.supplier_id
  ),
  -- كل اسم مؤهَّل: أعمدة RETURNS TABLE بتبقى متغيرات OUT جوه الدالة، فأي
  -- `select supplier_id from pu` بيلبس بين العمود والمتغير ويفشل وقت النداء.
  keys as (
    select pu.supplier_id from pu
    union select pp.supplier_id from paid_period pp
    union select sp.supplier_id from standalone_period sp
    union select rp.supplier_id from ret_period rp
  ),
  balance as (
    select k.supplier_id,
           coalesce(ap.total, 0)
             - coalesce(ap.paid, 0)
             - coalesce(ast.amount, 0)
             - coalesce(ar.returns, 0) as due
      from keys k
      left join all_purchases  ap  on ap.supplier_id  = k.supplier_id
      left join all_standalone ast on ast.supplier_id = k.supplier_id
      left join all_returns    ar  on ar.supplier_id  = k.supplier_id
  )
  select k.supplier_id,
         coalesce(pu.cnt, 0)::integer,
         coalesce(pu.purchases, 0),
         coalesce(pp.paid, 0) + coalesce(sp2.amount, 0),
         coalesce(rp.returns, 0),
         coalesce(b.due, 0)
    from keys k
    left join pu               on pu.supplier_id  = k.supplier_id
    left join paid_period      pp on pp.supplier_id = k.supplier_id
    left join standalone_period sp2 on sp2.supplier_id = k.supplier_id
    left join ret_period       rp on rp.supplier_id = k.supplier_id
    left join balance          b  on b.supplier_id  = k.supplier_id
   where coalesce(pu.cnt, 0) > 0
      or coalesce(pp.paid, 0) + coalesce(sp2.amount, 0) <> 0
      or coalesce(b.due, 0) <> 0
   order by coalesce(b.due, 0) desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_perf(p_metric text, p_value_ms numeric, p_screen text DEFAULT NULL::text, p_app text DEFAULT NULL::text, p_app_version text DEFAULT NULL::text, p_platform text DEFAULT NULL::text, p_company_id uuid DEFAULT NULL::uuid, p_meta jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_hour int;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_metric is null or p_value_ms is null then
    raise exception 'metric and value required' using errcode = '22023';
  end if;

  select count(*) into v_hour
    from public.perf_samples
   where user_id = v_user and occurred_at > now() - interval '1 hour';
  if v_hour >= 600 then
    return;
  end if;

  insert into public.perf_samples (
    app, app_version, platform, company_id, user_id, screen, metric, value_ms, meta
  ) values (
    p_app, p_app_version, p_platform, p_company_id, v_user, p_screen, p_metric, p_value_ms, p_meta
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_product_profit(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(product_id uuid, quantity_sold numeric, revenue numeric, cost numeric, profit numeric, invoice_count integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'reports.financial')) then
    raise exception 'التقارير المالية مسحوبة من حسابك (reports.financial). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;
  return query select * from public.report_product_profit_core(p_company_id, p_from, p_to);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_product_profit_core(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(product_id uuid, quantity_sold numeric, revenue numeric, cost numeric, profit numeric, invoice_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz        text;
  v_from_date date;
  v_to_date   date;
  v_from_ts   timestamptz;
  v_to_ts     timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_date := case when p_from is null then null else (p_from at time zone v_tz)::date end;
  v_to_date   := case when p_to   is null then null else (p_to   at time zone v_tz)::date end;

  -- حدود زمنية بتوقيت الشركة بدل مقارنة `date` بـ`date` (نفس إصلاح
  -- `report_profit_loss`): المقارنة القديمة كانت بتقص اليوم الأخير.
  v_from_ts := case when v_from_date is null then null
                    else (v_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when v_to_date is null then null
                    else ((v_to_date + 1)::timestamp at time zone v_tz) end;

  return query
  -- نسبة الإيراد الصافي لكل سطر بيع: بعد نصيبه من خصم فاتورته.
  -- بتتحسب على كل فترات الشركة (مش الفترة المختارة) لأن المرتجع في الشهر ده
  -- ممكن يكون على فاتورة من شهر فات، ولازم يخصم بنفس نسبة فاتورته الأصلية.
  with disc as (
    select i.id as sale_item_id,
           i.line_total as gross_rev,
           i.line_total - coalesce(
             i.line_total * coalesce(s.discount, 0)
             / nullif(sum(i.line_total) over (partition by s.id), 0), 0) as net_rev
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
       -- الصفوف اللي محتاجينها بس: سطور فواتير الفترة، + سطور الفواتير اللي
       -- عليها مرتجع في الفترة (عشان المرتجع ياخد نسبة فاتورته الأصلية).
       -- من غير الشرط ده الـCTE بتحسب كل سطر بيع في تاريخ الشركة مع كل
       -- استدعاء، والتقرير بيزحف على أي شركة قديمة.
       and (
             (
               (v_from_ts is null or s.sale_date >= v_from_ts)
               and (v_to_ts is null or s.sale_date <  v_to_ts)
             )
             or exists (
               -- الفلتر على مستوى **الفاتورة** مش السطر: لو فاتورة برّه
               -- الفترة عليها مرتجع في الفترة على سطر واحد، لازم كل سطورها
               -- تدخل مع بعض. وإلا الـwindow بتجمع سطر واحد بس، ونصيب
               -- السطر من الخصم يطلع أكبر من الحقيقي.
               select 1
                 from public.sale_return_items r2
                 join public.sale_returns sr2 on sr2.id = r2.return_id
                 join public.sale_items i2 on i2.id = r2.sale_item_id
                where i2.sale_id = s.id
                  and sr2.company_id = p_company_id
                  and sr2.status = 'confirmed'
                  and (v_from_ts is null
                       or sr2.return_date >= (v_from_ts at time zone v_tz)::date)
                  and (v_to_ts is null
                       or sr2.return_date <  ((v_to_ts at time zone v_tz)::date))
             )
           )
  ),
  sl as (
    -- الكمية بتتحوّل للوحدة الأساسية بمعامل التحويل بتاع وحدة السطر، عشان
    -- تبقى بنفس أساس التكلفة (حركات المخزون بالوحدة الأساسية). من غير كده
    -- صنف اتباع 3 كيلو + 1 علبة كان بيطلع «اتباع 4» وده رقم مالوش معنى.
    select i.product_id,
           i.quantity * coalesce(pu.conversion_factor, 1) as qty,
           d.net_rev as rev,
           i.sale_id as sale_id
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
      join disc d on d.sale_item_id = i.id
      left join public.product_units pu
             on pu.product_id = i.product_id
            and pu.unit_id = i.unit_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
       and (v_from_ts is null or s.sale_date >= v_from_ts)
       and (v_to_ts   is null or s.sale_date <  v_to_ts)
  ),
  si as (
    -- الإيراد صافي: سطور البيع (بعد الخصم) ناقص سطور المرتجعات المؤكدة —
    -- والمرتجع بيخصم بنسبة فاتورته الأصلية، مش بسعره الإجمالي، وإلا صافي
    -- إيراد المنتجات يطلع أعلى من صافي إيراد الأرباح والخسائر.
    -- التكلفة تحت بتيجي من حركات المخزون (وفيها return_in بالسالب أصلاً)،
    -- فمفيش خصم مزدوج.
    select u.product_id,
           sum(u.qty)               as qty,
           sum(u.rev)               as rev,
           count(distinct u.sale_id) as inv
      from (
        select sl.product_id, sl.qty, sl.rev, sl.sale_id
          from sl

        union all

        -- نفس تحويل الوحدة، ونفس نسبة خصم الفاتورة الأصلية.
        select r.product_id,
               -(r.quantity * coalesce(pu.conversion_factor, 1)) as qty,
               -(case when d.gross_rev is null or d.gross_rev = 0
                      then r.line_total
                      else r.line_total * (d.net_rev / d.gross_rev)
                 end) as rev,
               null::uuid    as sale_id
          from public.sale_return_items r
          join public.sale_returns sr on sr.id = r.return_id
          left join disc d on d.sale_item_id = r.sale_item_id
          left join public.product_units pu
                 on pu.product_id = r.product_id
                and pu.unit_id = r.unit_id
         where sr.company_id = p_company_id
           and sr.status = 'confirmed'
           and (v_from_ts is null or sr.return_date >= (v_from_ts at time zone v_tz)::date)
           and (v_to_ts   is null or sr.return_date <  ((v_to_ts at time zone v_tz)::date))
      ) u
     group by u.product_id
  ),
  mv as (
    -- نفس أساس الإيراد: تاريخ المستند اللي أنتج الحركة.
    select t.product_id, sum(t.c) as c
      from (
        select x.product_id,
               case when x.movement_type = 'return_in'
                    then -(abs(x.quantity) * coalesce(x.unit_cost, 0))
                    else  (abs(x.quantity) * coalesce(x.unit_cost, 0))
               end as c
          from public.stock_movements x
          join public.sales sx
            on sx.company_id = x.company_id
           and sx.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type in ('sale_out', 'return_in')
           and x.reference_type = 'sale'
           and sx.status = 'confirmed'
           and (v_from_ts is null or sx.sale_date >= v_from_ts)
           and (v_to_ts   is null or sx.sale_date <  v_to_ts)

        union all

        select x.product_id,
               -(abs(x.quantity) * coalesce(x.unit_cost, 0)) as c
          from public.stock_movements x
          join public.sale_returns sr
            on sr.company_id = x.company_id
           and sr.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type = 'return_in'
           and x.reference_type = 'sale_return'
           and sr.status = 'confirmed'
           and (v_from_ts is null or sr.return_date >= (v_from_ts at time zone v_tz)::date)
           and (v_to_ts   is null or sr.return_date <  ((v_to_ts at time zone v_tz)::date))
      ) t
     group by t.product_id
  )
  select coalesce(si.product_id, mv.product_id),
         coalesce(si.qty, 0),
         coalesce(si.rev, 0),
         coalesce(mv.c, 0),
         coalesce(si.rev, 0) - coalesce(mv.c, 0),
         coalesce(si.inv, 0)::integer
    from si
    full join mv on mv.product_id = si.product_id
   order by coalesce(si.rev, 0) - coalesce(mv.c, 0) desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_profit_loss(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(gross_revenue numeric, return_total numeric, net_revenue numeric, cost_of_goods_sold numeric, gross_profit numeric, operating_expenses numeric, salaries_expense numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'reports.financial')) then
    raise exception 'التقارير المالية مسحوبة من حسابك (reports.financial). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;
  return query select * from public.report_profit_loss_core(p_company_id, p_from, p_to);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_profit_loss_core(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(gross_revenue numeric, return_total numeric, net_revenue numeric, cost_of_goods_sold numeric, gross_profit numeric, operating_expenses numeric, salaries_expense numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz        text;
  v_from_date date;
  v_to_date   date;
  v_from_ts   timestamptz;
  v_to_ts     timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_date := case when p_from is null then null else (p_from at time zone v_tz)::date end;
  v_to_date   := case when p_to   is null then null else (p_to   at time zone v_tz)::date end;

  -- حدود زمنية بتوقيت الشركة، مش مقارنة `date` بـ`date`.
  --
  -- `sale_date` نوعه timestamptz؛ لما نقارنه بـ`v_to_date` (date) بيتحوّل
  -- لمنتصف ليل **توقيت الجلسة** (UTC)، فيقطع اليوم الأخير عند 02:00 القاهرة:
  -- كل فاتورة بعد 2 صباحًا من آخر يوم في الفترة كانت بتتقص، والتقرير بيطلع
  -- ناقص من غير أي رسالة خطأ.
  v_from_ts := case when v_from_date is null then null
                    else (v_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when v_to_date is null then null
                    else ((v_to_date + 1)::timestamp at time zone v_tz) end;

  return query
  with s as (
    select coalesce(sum(x.total), 0) as v
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (v_from_ts is null or x.sale_date >= v_from_ts)
       and (v_to_ts   is null or x.sale_date <  v_to_ts)
  ),
  r as (
    select coalesce(sum(x.total), 0) as v
      from public.sale_returns x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (v_from_ts is null or x.return_date >= (v_from_ts at time zone v_tz)::date)
       and (v_to_ts   is null or x.return_date <  ((v_to_ts at time zone v_tz)::date))
  ),
  m as (
    -- التكلفة بتتفلتر بتاريخ المستند اللي أنتجها، مش بتاريخ الحركة:
    --   * حركة الفاتورة (بيع أو إلغاء بيع) → sales.sale_date
    --   * حركة مرتجع → sale_returns.return_date
    -- والمرتجع دايمًا بالسالب لأنه بيرجّع تكلفة للبضاعة.
    select coalesce(sum(t.v), 0) as v
      from (
        select case when x.movement_type = 'return_in'
                    then -(abs(x.quantity) * coalesce(x.unit_cost, 0))
                    else  (abs(x.quantity) * coalesce(x.unit_cost, 0))
               end as v
          from public.stock_movements x
          join public.sales sx
            on sx.company_id = x.company_id
           and sx.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type in ('sale_out', 'return_in')
           and x.reference_type = 'sale'
           and sx.status = 'confirmed'
           and (v_from_ts is null or sx.sale_date >= v_from_ts)
           and (v_to_ts   is null or sx.sale_date <  v_to_ts)

        union all

        select -(abs(x.quantity) * coalesce(x.unit_cost, 0)) as v
          from public.stock_movements x
          join public.sale_returns sr
            on sr.company_id = x.company_id
           and sr.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type = 'return_in'
           and x.reference_type = 'sale_return'
           and sr.status = 'confirmed'
           and (v_from_ts is null or sr.return_date >= (v_from_ts at time zone v_tz)::date)
           and (v_to_ts   is null or sr.return_date <  ((v_to_ts at time zone v_tz)::date))
      ) t
  ),
  e as (
    select coalesce(sum(x.amount), 0) as v
      from public.expenses x
     where x.company_id = p_company_id
       and (v_from_ts is null or x.expense_date >= (v_from_ts at time zone v_tz)::date)
       and (v_to_ts   is null or x.expense_date <  ((v_to_ts at time zone v_tz)::date))
  ),
  sal as (
    select coalesce(sum(
             coalesce(x.base_amount, 0)
             + coalesce(x.bonuses, 0)
             - coalesce(x.deductions, 0)
           ), 0) as v
      from public.employee_salaries x
     where x.company_id = p_company_id
       and (v_from_ts is null or x.salary_month >= (v_from_ts at time zone v_tz)::date)
       and (v_to_ts   is null or x.salary_month <  ((v_to_ts at time zone v_tz)::date))
  )
  select s.v,
         r.v,
         s.v - r.v,
         m.v,
         (s.v - r.v) - m.v,
         e.v,
         sal.v
    from s, r, m, e, sal;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_receivables(p_company_id uuid)
 RETURNS TABLE(customer_id uuid, customer_name text, phone text, balance numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'reports.financial')) then
    raise exception 'التقارير المالية مسحوبة من حسابك (reports.financial). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;
  return query select * from public.report_receivables_core(p_company_id);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_receivables_core(p_company_id uuid)
 RETURNS TABLE(customer_id uuid, customer_name text, phone text, balance numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  select c.id,
         c.name,
         nullif(btrim(coalesce(c.phone, '')), ''),
         c.balance
    from public.customers c
   where c.company_id = p_company_id
     and c.balance > 0
   order by c.balance desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_stock_valuation(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, average_cost numeric, total_value numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  -- من غير مخزن: نفس التنفيذ الحالي بالحرف (الرقم ما يتغيّرش).
  if p_warehouse_id is null then
    return query
    select s.product_id, s.quantity_on_hand, s.average_cost, s.stock_value
      from public.stock_on_hand_by_product(p_company_id, p_branch_id) s
     order by s.stock_value desc;
    return;
  end if;

  -- مع مخزن: الكمية من رصيد المخزن، ومتوسط التكلفة لسه على مستوى الفرع
  -- (هو الرقم المحاسبي الوحيد اللي بنحتفظ بيه).
  return query
  with qty as (
    select ws.product_id, sum(ws.quantity_on_hand) as q
      from public.warehouse_balances ws
     where ws.company_id = p_company_id
       and ws.warehouse_id = p_warehouse_id
     group by ws.product_id
  ),
  cost as (
    select x.product_id,
           case when sum(x.quantity_on_hand) > 0
                then sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) / sum(x.quantity_on_hand)
                else 0 end as avg_cost
      from public.inventory_balances x
     where x.company_id = p_company_id
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  b as (
    select q.product_id,
           q.q as qty,
           q.q * coalesce(c.avg_cost, 0) as val
      from qty q
      left join cost c on c.product_id = q.product_id
     where q.q > 0
  )
  select b.product_id,
         b.qty,
         case when b.qty > 0 then b.val / b.qty else 0 end,
         b.val
    from b
   order by b.val desc;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.report_top_customers(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_limit integer DEFAULT 20)
 RETURNS TABLE(customer_id uuid, invoice_count integer, total_spent numeric, total_paid numeric, total_due numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with s as (
    select x.customer_id,
           count(*)          as cnt,
           sum(x.total)      as spent,
           sum(x.paid_amount) as paid
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and x.customer_id is not null
       and (p_from is null or x.sale_date >= p_from)
       and (p_to   is null or x.sale_date <= p_to)
     group by x.customer_id
  ),
  p as (
    select x.customer_id, sum(x.amount) as paid
      from public.customer_payments x
     where x.company_id = p_company_id
       and x.customer_id is not null
       and (p_from is null or x.created_at >= p_from)
       and (p_to   is null or x.created_at <= p_to)
     group by x.customer_id
  )
  select coalesce(s.customer_id, p.customer_id),
         coalesce(s.cnt, 0)::integer,
         coalesce(s.spent, 0),
         coalesce(s.paid, 0) + coalesce(p.paid, 0),
         coalesce(s.spent, 0) - (coalesce(s.paid, 0) + coalesce(p.paid, 0))
    from s
    full join p on p.customer_id = s.customer_id
   order by coalesce(s.spent, 0) desc
   limit greatest(coalesce(p_limit, 20), 1);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.request_header(p_name text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
AS $function$
declare
  v_headers json;
begin
  begin
    v_headers := current_setting('request.headers', true)::json;
  exception when others then
    return null;
  end;
  if v_headers is null then
    return null;
  end if;
  return nullif(v_headers->>p_name, '');
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.require_admin_permission(p_permission text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if not public.admin_has_permission(p_permission) then
    raise exception 'permission denied: %', p_permission using errcode = '42501';
  end if;

  if public.admin_mfa_required() and public.admin_aal() <> 'aal2' then
    if public.admin_mfa_exempt() then
      if not exists (
        select 1 from public.audit_logs a
         where a.entity_id = v_uid and a.action = 'mfa.exemption_used'
           and a.created_at >= date_trunc('day', now())
      ) then
        perform public.admin_audit(
          'mfa.exemption_used', 'admin_user', v_uid, null,
          'تنفيذ عملية إدارية بجلسة بخطوة واحدة بموجب استثناء إجبار المصادقة',
          null, jsonb_build_object('permission', p_permission), null
        );
      end if;
    elsif public.admin_session_elevated() then
      if not exists (
        select 1 from public.audit_logs a
         where a.entity_id = v_uid and a.action = 'mfa.device_elevated'
           and a.created_at >= date_trunc('day', now())
      ) then
        perform public.admin_audit(
          'mfa.device_elevated', 'admin_user', v_uid, null,
          'تنفيذ عملية إدارية بجلسة مرقّاة بجهاز موثوق',
          null, jsonb_build_object('permission', p_permission), null
        );
      end if;
    else
      raise exception 'mfa_required: يجب التحقق بخطوة ثانية (TOTP) قبل تنفيذ عمليات المنصة'
        using errcode = '42501';
    end if;
  end if;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.revoke_company_device(p_device_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company uuid;
  v_actor   uuid := auth.uid();
begin
  if v_actor is null then
    raise exception 'PERMISSION_DENIED: محتاج مستخدم مسجّل' using errcode = '42501';
  end if;
  select company_id into v_company
    from public.company_devices
   where id = p_device_id
   for update;
  if v_company is null then
    raise exception 'NOT_FOUND: الجهاز مش موجود' using errcode = 'P0002';
  end if;
  if not (public.is_platform_admin()
          or (public.is_company_member(v_company)
              and public.has_company_role(v_company, array['owner','admin','manager']))) then
    raise exception 'PERMISSION_DENIED: الحذف لصاحب الشركة أو المدير أو أدمن المنصة'
      using errcode = '42501';
  end if;
  update public.company_devices
     set removed_at = now(), removed_by = v_actor, updated_at = now()
   where id = p_device_id and removed_at is null;
  return jsonb_build_object(
    'ok', true, 'device_id', p_device_id,
    'usage', public.company_usage(v_company, 'devices'),
    'limit', public.company_plan_limit(v_company, 'devices')
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.revoke_public_execute_on_new_function()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  r record;
begin
  for r in
    select c.object_identity
      from pg_event_trigger_ddl_commands() c
     where c.object_type = 'function'
       and c.schema_name = 'public'
       and not c.in_extension
  loop
    begin
      execute format('revoke execute on function %s from public, anon', r.object_identity);
    exception when others then
      null;
    end;
  end loop;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.sale_snapshot_figures(p_previous_balance numeric, p_sale_total numeric, p_payment_legs numeric, p_balance_payments numeric)
 RETURNS TABLE(previous_balance numeric, total_required numeric, paid_at_sale numeric, new_balance numeric)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select
    coalesce(p_previous_balance, 0),
    coalesce(p_previous_balance, 0) + coalesce(p_sale_total, 0),
    -- الأرجل مسقوفة عند إجمالي الفاتورة: أي زيادة عليها هي سداد رصيد قديم،
    -- وبتتسجل كدفعة رصيد لوحدها. من غير السقف الجزء ده بيتحسب مرتين في الكاش.
    least(coalesce(p_payment_legs, 0), coalesce(p_sale_total, 0))
      + coalesce(p_balance_payments, 0),
    coalesce(p_previous_balance, 0) + coalesce(p_sale_total, 0)
      - (least(coalesce(p_payment_legs, 0), coalesce(p_sale_total, 0))
         + coalesce(p_balance_payments, 0))
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.sales_fill_rep_id()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.sales_rep_id is null
     and coalesce(current_setting('hesaby.rep_sale', true), 'off') = 'on' then
    new.sales_rep_id := public.current_sales_rep_id(new.company_id);
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.sales_uncollected_total(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_status text DEFAULT NULL::text, p_payment_status text DEFAULT NULL::text, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_customer_id uuid DEFAULT NULL::uuid, p_customer_ids uuid[] DEFAULT NULL::uuid[], p_invoice_search text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with scope as (
    select s.total, s.paid_amount, s.customer_id
      from public.sales s
     where s.company_id = p_company_id
       and s.status = coalesce(p_status, 'confirmed')
       and (p_branch_id is null or s.branch_id = p_branch_id)
       and (p_payment_status is null or s.payment_status = p_payment_status)
       and (p_from is null or s.sale_date >= p_from)
       and (p_to is null or s.sale_date <= p_to)
       and (p_customer_id is null or s.customer_id = p_customer_id)
       and (
             nullif(trim(coalesce(p_invoice_search, '')), '') is null
             or s.invoice_number ilike '%' || trim(p_invoice_search) || '%'
             or (p_customer_ids is not null and s.customer_id = any(p_customer_ids))
           )
  ),
  dues as (
    select coalesce(sum(greatest(total - paid_amount, 0)), 0)::numeric as gross,
           count(*) filter (where total - paid_amount > 0)::bigint as invoices_with_due
      from scope
  ),
  credits as (
    -- نفس شرط «الخصم شغال» مكرر هنا وفي jsonb تحت: الـCTE مفيهاش أعمدة
    -- محجوزة ولا اسم زي on، عشان ما نقعش في كلمة محجوزة تاني.
    select coalesce(sum(r.total), 0)::numeric as amount
      from public.sale_returns r
     where p_payment_status is null
       and nullif(btrim(coalesce(p_invoice_search, '')), '') is null
       and (p_status is null or p_status = 'confirmed')
       and r.company_id = p_company_id
       and r.status = 'confirmed'
       and r.refund_method = 'credit_note'
       and r.total > 0
       and (p_branch_id is null or r.branch_id = p_branch_id)
       and (p_from is null or r.return_date >= (p_from at time zone 'UTC')::date)
       and (p_to is null or r.return_date <= (p_to at time zone 'UTC')::date)
       and (p_customer_id is null or r.customer_id = p_customer_id)
       and (p_customer_ids is null or r.customer_id = any(p_customer_ids))
  )
  select jsonb_build_object(
           'uncollected_total', greatest(d.gross - c.amount, 0),
           'uncollected_gross', d.gross,
           'credit_notes_total', c.amount,
           'credit_notes_applied', (
             p_payment_status is null
             and nullif(btrim(coalesce(p_invoice_search, '')), '') is null
             and (p_status is null or p_status = 'confirmed')
           ),
           'invoices_with_due', d.invoices_with_due
         )
    from dues d
    cross join credits c;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.seed_cash_for_company(p_company_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.cash_accounts (company_id, name, type)
  values (p_company_id, 'الخزنة النقدية', 'cash')
  on conflict (company_id, name) do nothing;

  insert into public.cash_accounts (company_id, name, type)
  values (p_company_id, 'حساب البطاقة', 'card')
  on conflict (company_id, name) do nothing;

  insert into public.cash_categories (company_id, name, kind, is_system)
  values
    (p_company_id, 'بيع نقدي',           'income',  true),
    (p_company_id, 'بيع بطاقة',          'income',  true),
    (p_company_id, 'دفعة عميل',          'income',  true),
    (p_company_id, 'إيرادات أخرى',       'income',  true),
    (p_company_id, 'مشتريات',            'expense', true),
    (p_company_id, 'دفعة مورد',          'expense', true),
    (p_company_id, 'إيجار',              'expense', true),
    (p_company_id, 'كهرباء ومياه',       'expense', true),
    (p_company_id, 'إنترنت واتصالات',    'expense', true),
    (p_company_id, 'رواتب',              'expense', true),
    (p_company_id, 'سلف موظفين',         'expense', true),
    (p_company_id, 'صيانة',              'expense', true),
    (p_company_id, 'نقل وشحن',           'expense', true),
    (p_company_id, 'مصاريف أخرى',        'expense', true),
    (p_company_id, 'تحويل بين الحسابات', 'transfer', true)
  on conflict (company_id, name) do nothing;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_client_uuid_from_context()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_context text;
begin
  if new.client_uuid is not null then
    return new;
  end if;

  v_context := nullif(current_setting('app.client_uuid', true), '');
  if v_context is not null then
    new.client_uuid := v_context::uuid;
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_company_plan_limits_on_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_plan public.subscription_plans%rowtype;
begin
  if new.plan_id is null then
    select * into v_plan
      from public.subscription_plans sp
     where sp.is_active
       and coalesce((sp.features ->> 'trial_days')::int, 0) > 0
       and (sp.features ->> 'trial_plan') = 'true'
     order by sp.sort_order asc
     limit 1;
    if v_plan.id is null then
      select * into v_plan
        from public.subscription_plans sp
       where sp.is_active
         and coalesce((sp.features ->> 'trial_days')::int, 0) > 0
         and (sp.features ->> 'package') = 'distributor'
       order by sp.sort_order asc
       limit 1;
    end if;
    if v_plan.id is null then
      select * into v_plan
        from public.subscription_plans sp
       where sp.is_active
         and coalesce((sp.features ->> 'trial_days')::int, 0) > 0
       order by sp.max_users asc nulls last, sp.sort_order asc
       limit 1;
    end if;
  else
    select * into v_plan
      from public.subscription_plans sp
     where sp.id::text = new.plan_id or sp.name = new.plan_id
     order by sp.is_active desc
     limit 1;
  end if;
  if v_plan.id is null then
    return new;
  end if;
  new.max_users    := v_plan.max_users;
  new.max_branches := v_plan.max_branches;
  new.max_reps     := v_plan.max_reps;
  new.max_products := v_plan.max_products;
  new.max_devices  := v_plan.max_devices;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_purchase_warehouse(p_purchase_id uuid, p_warehouse_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company uuid;
  v_branch  uuid;
  v_status  text;
  v_wh      uuid;
begin
  select company_id, branch_id, status into v_company, v_branch, v_status
    from public.purchases where id = p_purchase_id;

  if v_company is null then
    raise exception 'فاتورة الشراء مش موجودة' using errcode = '22023';
  end if;

  if not public.is_company_member(v_company) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'الفاتورة مش مسودة — المخزن ما يتغيرش بعد التأكيد'
      using errcode = '22023';
  end if;

  select w.id into v_wh
    from public.warehouses w
   where w.id = p_warehouse_id
     and w.company_id = v_company
     and w.kind = 'main'
     and w.is_active is not false
     and (w.branch_id = v_branch or w.branch_id is null);

  if v_wh is null then
    raise exception 'المخزن مش تابع للفرع أو مش مخزن رئيسي: %', p_warehouse_id
      using errcode = '22023';
  end if;

  update public.purchases set warehouse_id = v_wh where id = p_purchase_id;
  return v_wh;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_rep_target(p_company_id uuid, p_sales_rep_id uuid, p_kind text, p_amount numeric, p_rate numeric, p_effective_from date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id     uuid;
  v_rep_id uuid;
  v_from   date;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can set a target'
      using errcode = '42501';
  end if;

  if p_kind not in ('monthly_target', 'net_sales_commission') then
    raise exception 'Unknown target kind: %', p_kind using errcode = '22023';
  end if;

  v_from := date_trunc('month', coalesce(p_effective_from, current_date))::date;

  if p_sales_rep_id is not null then
    select rep_id into v_rep_id
    from public.sales_reps
    where id = p_sales_rep_id and company_id = p_company_id;
    if not found then
      raise exception 'Rep % is not in company %', p_sales_rep_id, p_company_id
        using errcode = '22023';
    end if;
  end if;

  insert into public.rep_target_settings (
    company_id, sales_rep_id, rep_id, effective_from, kind, amount, rate, created_by
  )
  values (
    p_company_id, p_sales_rep_id, v_rep_id, v_from, p_kind,
    case when p_kind = 'monthly_target' then p_amount end,
    case when p_kind = 'net_sales_commission' then p_rate end,
    auth.uid()
  )
  on conflict (
    company_id,
    coalesce(sales_rep_id, '00000000-0000-0000-0000-000000000000'::uuid),
    effective_from,
    kind
  )
  do update set
    amount     = excluded.amount,
    rate       = excluded.rate,
    rep_id     = excluded.rep_id,
    created_by = excluded.created_by,
    created_at = now()
  returning id into v_id;

  return v_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_sale_warehouse(p_sale_id uuid, p_warehouse_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company uuid;
  v_branch  uuid;
  v_status  text;
  v_wh      uuid;
begin
  select company_id, branch_id, status into v_company, v_branch, v_status
    from public.sales where id = p_sale_id;

  if v_company is null then
    raise exception 'الفاتورة مش موجودة' using errcode = '22023';
  end if;

  if not public.is_company_member(v_company) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  -- المخزن بيتغير على المسودة بس. بعد التأكيد الحركة اتكتبت خلاص.
  if v_status <> 'draft' then
    raise exception 'الفاتورة مش مسودة — المخزن ما يتغيرش بعد التأكيد'
      using errcode = '22023';
  end if;

  select w.id into v_wh
    from public.warehouses w
   where w.id = p_warehouse_id
     and w.company_id = v_company
     and w.kind = 'main'
     and w.is_active is not false
     and (w.branch_id = v_branch or w.branch_id is null);

  if v_wh is null then
    raise exception 'المخزن مش تابع للفرع أو مش مخزن رئيسي: %', p_warehouse_id
      using errcode = '22023';
  end if;

  update public.sales set warehouse_id = v_wh where id = p_sale_id;
  return v_wh;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_stock_count_item_actual(p_item_id uuid, p_actual_quantity numeric, p_notes text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_company_id uuid;
  v_status     text;
begin
  if p_actual_quantity is null or p_actual_quantity < 0 then
    raise exception 'Validation failed: actual_quantity must be >= 0'
      using errcode = '22023';
  end if;

  select sci.company_id, scs.status
    into v_company_id, v_status
  from public.stock_count_items sci
  join public.stock_count_sessions scs on scs.id = sci.session_id
  where sci.id = p_item_id;

  if v_company_id is null then
    raise exception 'Not found: stock_count_item %', p_item_id
      using errcode = 'P0002';
  end if;

  if public.is_company_member(v_company_id) is distinct from true then
    raise exception 'Permission denied: not a member'
      using errcode = '42501';
  end if;

  if public.has_permission(v_company_id, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'Validation failed: session is %, not draft', v_status
      using errcode = '22023';
  end if;

  update public.stock_count_items
  set actual_quantity = p_actual_quantity,
      notes           = nullif(p_notes, ''),
      updated_at      = now()
  where id = p_item_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_stock_count_warehouse(p_session_id uuid, p_warehouse_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_company uuid;
  v_branch  uuid;
  v_status  text;
  v_wh      uuid;
  v_open_session uuid;
begin
  select company_id, branch_id, status into v_company, v_branch, v_status
    from public.stock_count_sessions where id = p_session_id;

  if v_company is null then
    raise exception 'جلسة الجرد مش موجودة' using errcode = '22023';
  end if;

  if not public.is_company_member(v_company) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  if public.has_permission(v_company, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust' using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'جلسة الجرد مش مسودة — المخزن ما يتغيرش' using errcode = '22023';
  end if;

  select w.id into v_wh
    from public.warehouses w
   where w.id = p_warehouse_id
     and w.company_id = v_company
     and w.kind = 'main'
     and w.is_active is not false
     and (w.branch_id = v_branch or w.branch_id is null);

  if v_wh is null then
    raise exception 'المخزن مش تابع للفرع أو مش مخزن رئيسي: %', p_warehouse_id
      using errcode = '22023';
  end if;

  -- مخزن واحد ما يتجردش مرتين في نفس الوقت: لو فيه جلسة مسودة تانية لنفس
  -- المخزن، بنوقف ونقول رقمها بدل ما نعمل جردين متوازيين على نفس البضاعة.
  select id into v_open_session
    from public.stock_count_sessions
   where company_id = v_company
     and warehouse_id = v_wh
     and status = 'draft'
     and id <> p_session_id
   limit 1;

  if v_open_session is not null then
    raise exception 'في جلسة جرد مفتوحة على المخزن ده بالفعل: %', v_open_session
      using errcode = '23505';
  end if;

  update public.stock_count_sessions
     set warehouse_id = v_wh, updated_at = now()
   where id = p_session_id;

  -- إعادة بناء البنود: الرصيد المتوقع بقى رصيد المخزن، وأي إدخال سابق
  -- كان على أرقام الفرع فمش صالح.
  delete from public.stock_count_items where session_id = p_session_id;

  insert into public.stock_count_items (
    company_id, session_id, product_id, unit_id, expected_quantity
  )
  select
    v_company,
    p_session_id,
    ws.product_id,
    p.default_unit_id,
    ws.quantity_on_hand
  from public.warehouse_balances ws
  join public.products p
    on p.id = ws.product_id
   and p.company_id = v_company
  where ws.company_id   = v_company
    and ws.warehouse_id = v_wh;

  insert into public.stock_count_items (
    company_id, session_id, product_id, unit_id, expected_quantity
  )
  select
    v_company,
    p_session_id,
    p.id,
    p.default_unit_id,
    0
  from public.products p
  where p.company_id = v_company
    and p.is_active = true
    and not exists (
      select 1 from public.stock_count_items sci
      where sci.session_id = p_session_id
        and sci.product_id = p.id
    );

  return v_wh;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_stock_movement_cost_from_average()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_avg numeric(15,4);
begin
  if new.movement_type = 'sale_out' and new.reference_type = 'sale' then
    null;
  elsif new.movement_type = 'return_in' then
    null;
  else
    return new;
  end if;

  select ib.average_cost into v_avg
    from public.inventory_balances ib
   where ib.branch_id = new.branch_id
     and ib.product_id = new.product_id;

  if v_avg is null or v_avg <= 0 then
    select p.cost_price into v_avg
      from public.products p
     where p.id = new.product_id;
  end if;

  new.unit_cost := coalesce(v_avg, 0);
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at := now();
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.set_warehouses_treasuries_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.shifts_fill_difference()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  -- الفرق محسوب من الرقمين، مش مُدخل من المستخدم.
  if new.actual_closing_balance is not null
     and new.expected_closing_balance is not null then
    new.difference := new.actual_closing_balance - new.expected_closing_balance;
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.snapshot_sale_line_costs()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item      record;
  v_factor    numeric;
  v_unit_cost numeric;
begin
  for v_item in
    select id, product_id, unit_id
      from public.sale_items
     where sale_id = new.id
       and unit_cost is null
  loop
    v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);

    select coalesce(nullif(ib.average_cost, 0), p.cost_price, 0)
      into v_unit_cost
      from public.products p
      left join public.inventory_balances ib
        on ib.product_id = p.id
       and ib.branch_id = new.branch_id
     where p.id = v_item.product_id;

    if v_unit_cost is null then
      v_unit_cost := 0;
    end if;

    update public.sale_items
       set unit_cost = v_unit_cost
     where id = v_item.id
       and unit_cost is null;
  end loop;

  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.stamp_cancelled_by()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.status = 'cancelled' and old.status is distinct from 'cancelled' then
    new.cancelled_by := coalesce(auth.uid(), new.cancelled_by);
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.stock_breach_is_offline_sale(p_movement stock_movements)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_movement.movement_type = 'sale_out'
     and p_movement.reference_type = 'sale'
     and p_movement.reference_id is not null
     and exists (
       select 1
       from public.sales s
       where s.id = p_movement.reference_id
         and s.client_uuid is not null
     );
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.stock_movements_fill_warehouse()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sales_rep uuid;
  v_doc_wh    uuid;
begin
  if new.warehouse_id is not null or new.branch_id is null then
    return new;
  end if;

  -- (0) مخزن المستند: الفاتورة/الجرد اللي الحركة طالعة منه.
  if new.reference_type is not null and new.reference_id is not null then
    if new.reference_type = 'sale' then
      select s.warehouse_id into v_doc_wh
        from public.sales s where s.id = new.reference_id limit 1;
    elsif new.reference_type = 'purchase' then
      select p.warehouse_id into v_doc_wh
        from public.purchases p where p.id = new.reference_id limit 1;
    elsif new.reference_type = 'sale_return' then
      select r.warehouse_id into v_doc_wh
        from public.sale_returns r where r.id = new.reference_id limit 1;
    elsif new.reference_type = 'stock_count' then
      select c.warehouse_id into v_doc_wh
        from public.stock_count_sessions c where c.id = new.reference_id limit 1;
    end if;

    if v_doc_wh is not null then
      new.warehouse_id := v_doc_wh;
      return new;
    end if;
  end if;

  -- (1) بيع مندوب: مخزن العهدة بتاعه.
  if new.reference_type = 'sale' and new.reference_id is not null then
    select s.sales_rep_id into v_sales_rep
      from public.sales s where s.id = new.reference_id limit 1;

    if v_sales_rep is not null then
      select w.id into new.warehouse_id
        from public.warehouses w
       where w.company_id = new.company_id
         and w.sales_rep_id = v_sales_rep
         and w.kind = 'rep_custody'
         and w.is_active is not false
       order by w.id
       limit 1;

      if new.warehouse_id is not null then
        return new;
      end if;
    end if;
  end if;

  -- (2) الافتراضي: المخزن المعلّم افتراضي للفرع، وإلا الأقدم (سلوك ما قبل 20261219).
  select w.id into new.warehouse_id
    from public.warehouses w
   where w.company_id = new.company_id
     and w.branch_id  = new.branch_id
     and w.kind       = 'main'
     and w.is_active is not false
   order by w.is_default desc, w.created_at nulls last, w.id
   limit 1;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.stock_on_hand_by_product(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, average_cost numeric, stock_value numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with branch as (
    select x.product_id,
           sum(x.quantity_on_hand)                                as qty,
           sum(x.quantity_on_hand * coalesce(x.average_cost, 0))  as val
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  -- مخزون العهد: كل حركة على مخزن نوعه rep_custody. الموجب = بضاعة مع المندوب.
  custody as (
    select sm.product_id,
           sum(sm.quantity) as qty
      from public.stock_movements sm
      join public.warehouses w on w.id = sm.warehouse_id
     where sm.company_id = p_company_id
       and w.kind = 'rep_custody'
       and (p_branch_id is null or w.branch_id = p_branch_id)
     group by sm.product_id
  ),
  merged as (
    select coalesce(b.product_id, c.product_id) as product_id,
           coalesce(b.qty, 0)                   as branch_qty,
           coalesce(b.val, 0)                   as branch_val,
           coalesce(c.qty, 0)                   as custody_qty
      from branch b
      full join custody c on c.product_id = b.product_id
  )
  select m.product_id,
         m.branch_qty + m.custody_qty as quantity_on_hand,
         case when m.branch_qty > 0
              then m.branch_val / m.branch_qty
              else coalesce(p.cost_price, 0)
         end                          as average_cost,
         m.branch_val
           + m.custody_qty * case when m.branch_qty > 0
                                  then m.branch_val / m.branch_qty
                                  else coalesce(p.cost_price, 0)
                             end  as stock_value
    from merged m
    left join public.products p on p.id = m.product_id
   where m.branch_qty + m.custody_qty > 0;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.stock_record_negative(p_movement stock_movements, p_shortfall numeric, p_warehouse_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.stock_negative_review (
    company_id, branch_id, warehouse_id, product_id, sale_id, movement_id, shortfall
  ) values (
    p_movement.company_id,
    p_movement.branch_id,
    p_warehouse_id,
    p_movement.product_id,
    p_movement.reference_id,
    p_movement.id,
    p_shortfall
  )
  on conflict (movement_id) do nothing;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.subscription_apply_core(p_payment_id uuid, p_source text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_pay      public.subscription_payments;
  v_plan     public.subscription_plans;
  v_company  public.companies;
  v_before   jsonb;
  v_after    jsonb;
  v_until    timestamptz;
  v_lifetime boolean;
  v_touched  uuid;
begin
  select * into v_pay
    from public.subscription_payments
   where id = p_payment_id
     for update;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.applied_at is not null then
    select c.subscribed_until into v_until
      from public.companies c where c.id = v_pay.company_id;
    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'payment_id', p_payment_id,
      'company_id', v_pay.company_id,
      'subscribed_until', v_until
    );
  end if;
  if v_pay.status <> 'received' then
    raise exception 'payment_not_received' using errcode = '22023';
  end if;
  if v_pay.plan_id is null then
    raise exception 'payment_without_plan' using errcode = '22023';
  end if;
  select * into v_plan from public.subscription_plans where id = v_pay.plan_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  select * into v_company from public.companies where id = v_pay.company_id;
  if not found then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;
  v_lifetime := (v_plan.billing_cycle = 'lifetime' or v_plan.duration_days is null);
  v_until := case
               when v_lifetime then timestamptz '2100-01-30 00:00:00+00'
               when v_pay.period_end is not null then v_pay.period_end::timestamptz
               else greatest(coalesce(v_company.subscribed_until, now()), now())
                    + (v_plan.duration_days * interval '1 day')
             end;
  v_before := jsonb_build_object(
    'subscription_status', v_company.subscription_status,
    'plan_id',             v_company.plan_id,
    'subscribed_until',    v_company.subscribed_until,
    'billing_cycle',       v_company.billing_cycle,
    'is_lifetime',         v_company.is_lifetime,
    'max_users',           v_company.max_users,
    'max_branches',        v_company.max_branches,
    'max_products',        v_company.max_products,
    'max_invoices_month',  v_company.max_invoices_month,
    'max_reps',            v_company.max_reps,
    'max_devices',         v_company.max_devices
  );
  update public.companies
     set subscription_status     = 'active',
         plan_id                 = coalesce(v_plan.tier, plan_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = case when v_lifetime then billing_cycle
                                        else v_plan.billing_cycle end,
         is_lifetime             = v_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         max_users               = v_plan.max_users,
         max_branches            = v_plan.max_branches,
         max_products            = v_plan.max_products,
         max_invoices_month      = v_plan.max_invoices_month,
         max_reps                = v_plan.max_reps,
         max_devices             = v_plan.max_devices,
         updated_at              = now()
   where id = v_pay.company_id
  returning jsonb_build_object(
              'subscription_status', subscription_status,
              'plan_id',             plan_id,
              'subscribed_until',    subscribed_until,
              'billing_cycle',       billing_cycle,
              'is_lifetime',         is_lifetime,
              'max_users',           max_users,
              'max_branches',        max_branches,
              'max_products',        max_products,
              'max_invoices_month',  max_invoices_month,
              'max_reps',            max_reps,
              'max_devices',         max_devices
            ) into v_after;
  update public.subscription_payments
     set applied_at  = now(),
         applied_by  = coalesce(auth.uid(), applied_by),
         verified_by = coalesce(verified_by, auth.uid()),
         verified_at = coalesce(verified_at, now())
   where id = p_payment_id
     and applied_at is null
  returning id into v_touched;
  if v_touched is null then
    return jsonb_build_object('ok', true, 'duplicate', true, 'payment_id', p_payment_id);
  end if;
  if p_source = 'admin' then
    perform public.admin_audit(
      'payment.apply', 'subscription_payment', p_payment_id,
      v_company.name || ' — ' || v_plan.label,
      p_reason, v_before, v_after,
      jsonb_build_object(
        'plan', v_plan.name,
        'plan_code', v_plan.code,
        'amount', v_pay.amount,
        'currency', v_pay.currency,
        'source', p_source
      )
    );
  end if;
  return jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'payment_id', p_payment_id,
    'company_id', v_pay.company_id,
    'subscribed_until', v_until,
    'is_lifetime', v_lifetime,
    'before', v_before,
    'after', v_after
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.subscription_gateway_payment(p_gateway_id text, p_provider_txn_id text, p_payment_id uuid, p_amount numeric, p_currency text DEFAULT 'EGP'::text, p_payload jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_pay      public.subscription_payments;
  v_event_id uuid;
  v_result   jsonb;
  v_currency text := coalesce(nullif(btrim(p_currency), ''), 'EGP');
begin
  if not (coalesce(auth.role(), '') = 'service_role'
          or session_user in ('postgres', 'supabase_admin')) then
    raise exception 'gateway_caller_not_allowed' using errcode = '42501';
  end if;
  if coalesce(btrim(p_gateway_id), '') = ''
     or coalesce(btrim(p_provider_txn_id), '') = '' then
    raise exception 'gateway_event_missing_ids' using errcode = '22023';
  end if;
  insert into public.subscription_payment_events
    (gateway_id, provider_txn_id, payment_id, event_status, amount, currency, payload)
  values
    (btrim(p_gateway_id), btrim(p_provider_txn_id), p_payment_id, 'received',
     p_amount, v_currency, coalesce(p_payload, '{}'::jsonb))
  on conflict (gateway_id, provider_txn_id) do nothing
  returning id into v_event_id;
  if v_event_id is null then
    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'gateway_id', btrim(p_gateway_id),
      'provider_txn_id', btrim(p_provider_txn_id)
    );
  end if;
  select * into v_pay
    from public.subscription_payments
   where id = p_payment_id
     for update;
  if not found then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'payment_not_found'
     where id = v_event_id;
    return jsonb_build_object('ok', false, 'rejected', 'payment_not_found', 'payment_id', p_payment_id);
  end if;
  if p_amount is null or v_pay.amount is null or p_amount <> v_pay.amount then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'amount_mismatch'
     where id = v_event_id;
    return jsonb_build_object(
      'ok', false,
      'rejected', 'amount_mismatch',
      'expected_amount', v_pay.amount,
      'received_amount', p_amount
    );
  end if;
  if v_currency <> coalesce(v_pay.currency, 'EGP') then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'currency_mismatch'
     where id = v_event_id;
    return jsonb_build_object(
      'ok', false,
      'rejected', 'currency_mismatch',
      'expected_currency', coalesce(v_pay.currency, 'EGP'),
      'received_currency', v_currency
    );
  end if;
  update public.subscription_payments
     set status      = 'received',
         gateway_ref = btrim(p_provider_txn_id),
         verified_at = coalesce(verified_at, now())
   where id = p_payment_id;
  v_result := public.subscription_apply_core(
    p_payment_id, 'gateway',
    'تأكيد دفع من البوابة ' || btrim(p_gateway_id)
  );
  update public.subscription_payment_events
     set event_status = 'applied'
   where id = v_event_id;
  return v_result || jsonb_build_object(
    'gateway_id', btrim(p_gateway_id),
    'provider_txn_id', btrim(p_provider_txn_id)
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.sync_tenant_to_jwt()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    IF NEW.tenant_id IS NOT NULL THEN
        UPDATE auth.users
           SET raw_app_meta_data = COALESCE(raw_app_meta_data, '{}'::jsonb)
                                 || jsonb_build_object('tenant_id', NEW.tenant_id::text)
         WHERE id = NEW.id;
    END IF;
    RETURN NEW;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.transfer_stock(p_company_id uuid, p_from_warehouse_id uuid, p_to_warehouse_id uuid, p_items jsonb, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_from_branch uuid;
  v_to_branch   uuid;
  v_from_kind   text;
  v_to_kind     text;
  v_ref         uuid := gen_random_uuid();
  v_item        jsonb;
  v_pid         uuid;
  v_qty         numeric;
  v_avail       numeric;
  v_name        text;
  v_count       int := 0;
begin
  if not public.has_permission(p_company_id, 'inventory.adjust') then
    raise exception 'Permission denied: inventory.adjust required'
      using errcode = '42501';
  end if;

  if p_from_warehouse_id is null or p_to_warehouse_id is null then
    raise exception 'المخزن المصدر والهدف مطلوبين' using errcode = '22023';
  end if;

  if p_from_warehouse_id = p_to_warehouse_id then
    raise exception 'المخزن المصدر والهدف واحد' using errcode = '22023';
  end if;

  select branch_id, kind into v_from_branch, v_from_kind
  from public.warehouses
  where id = p_from_warehouse_id and company_id = p_company_id;

  if v_from_branch is null then
    raise exception 'المخزن المصدر مش تابع للشركة دي' using errcode = '22023';
  end if;

  select branch_id, kind into v_to_branch, v_to_kind
  from public.warehouses
  where id = p_to_warehouse_id and company_id = p_company_id;

  if v_to_branch is null then
    raise exception 'المخزن الهدف مش تابع للشركة دي' using errcode = '22023';
  end if;

  -- التحويل هنا بين مخزنين رئيسيين. عهدة المندوب بتمر على custody_transfer_stock.
  if v_from_kind <> 'main' or v_to_kind <> 'main' then
    raise exception 'التحويل بين المخازن الرئيسية بس (المصدر % / الهدف %)',
      v_from_kind, v_to_kind using errcode = '22023';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'مفيش أصناف في التحويل' using errcode = '22023';
  end if;

  for v_item in select * from jsonb_array_elements(p_items) loop
    v_pid := (v_item->>'product_id')::uuid;
    v_qty := (v_item->>'quantity')::numeric;

    if v_pid is null or v_qty is null or v_qty <= 0 then
      raise exception 'صنف أو كمية غير صحيحة في التحويل: %', v_item
        using errcode = '22023';
    end if;

    if not exists (
      select 1 from public.products
      where id = v_pid and company_id = p_company_id
    ) then
      raise exception 'الصنف % مش تابع للشركة دي', v_pid using errcode = '22023';
    end if;

    select coalesce(quantity_on_hand, 0) into v_avail
    from public.warehouse_balances
    where warehouse_id = p_from_warehouse_id and product_id = v_pid;

    if coalesce(v_avail, 0) < v_qty then
      select name into v_name from public.products where id = v_pid;
      raise exception 'الكمية غير كافية: صنف «%» — المتاح %، المطلوب %',
        coalesce(v_name, v_pid::text), coalesce(v_avail, 0), v_qty
        using errcode = '22023';
    end if;

    insert into public.stock_movements (
      company_id, branch_id, warehouse_id, product_id, movement_type,
      quantity, unit_cost, reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_from_branch, p_from_warehouse_id, v_pid, 'transfer_out',
      -v_qty, null, 'transfer', v_ref, p_notes, auth.uid()
    );

    insert into public.stock_movements (
      company_id, branch_id, warehouse_id, product_id, movement_type,
      quantity, unit_cost, reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_to_branch, p_to_warehouse_id, v_pid, 'transfer_in',
      v_qty, null, 'transfer', v_ref, p_notes, auth.uid()
    );

    v_count := v_count + 1;
  end loop;

  return jsonb_build_object(
    'reference',   v_ref,
    'from',        p_from_warehouse_id,
    'to',          p_to_warehouse_id,
    'items_count', v_count
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_from_advance()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_account_id  uuid;
  v_category_id uuid;
begin
  v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  if v_account_id is null then
    return new;
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'سلف موظفين');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by
  ) values (
    new.company_id, v_account_id, v_category_id, 'out', new.amount,
    'advance', new.id,
    coalesce(new.reason, 'سلفة موظف'),
    new.notes,
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_from_customer_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_type        text;
  v_treasury_id uuid;
  v_account_id  uuid;
  v_category_id uuid;
begin
  -- تحصيل بواسطة مندوب عهدة: الحركة تروح على خزنة المندوب، مش الرئيسية.
  if new.sales_rep_id is not null then
    select treasury_id into v_treasury_id
      from public.sales_reps
     where id = new.sales_rep_id
       and rep_type = 'custody'
       and is_active = true;
  end if;

  v_type := public.cash_method_to_account_type(coalesce(new.method, 'cash'));
  v_account_id := public.cash_default_account_id(new.company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = v_type || '_account_missing',
      detail  = format(
        'الدفعة بطريقة %s محتاجة حساب خزنة من نوع %s، والشركة %s ماعندهاش حساب بالشكل ده.',
        coalesce(new.method, 'cash'), v_type, new.company_id
      ),
      hint    = 'شغّل ensure_cash_accounts للشركة، أو أضف حساب خزنة من النوع ده من شاشة الخزنة.';
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'دفعة عميل');

  insert into public.cash_transactions (
    company_id, account_id, treasury_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by, transaction_date
  ) values (
    new.company_id,
    v_account_id,
    v_treasury_id,
    v_category_id,
    'in',
    new.amount,
    'customer_payment',
    new.id,
    coalesce(new.reference, new.id::text),
    'تحصيل من عميل' ||
      case when v_treasury_id is not null then ' (عهدة مندوب)' else '' end,
    coalesce(new.created_by, auth.uid()),
    now()
  );

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_from_expense()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type        text;
  v_account_id  uuid;
begin
  v_type := public.cash_method_to_account_type(new.payment_method);
  v_account_id := public.cash_default_account_id(new.company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  end if;
  if v_account_id is null then
    return new;
  end if;

  insert into public.cash_transactions (
    company_id, branch_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by
  ) values (
    new.company_id, new.branch_id, v_account_id, new.category_id,
    'out', new.amount,
    'expense', new.id,
    coalesce(new.reference, new.description),
    new.notes,
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_from_salary()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type        text;
  v_account_id  uuid;
  v_category_id uuid;
begin
  -- Only on transition to "paid" (paid_at just set).
  if (tg_op = 'UPDATE') then
    if old.paid_at is not null then
      return new;
    end if;
    if new.paid_at is null then
      return new;
    end if;
  elsif (tg_op = 'INSERT') then
    if new.paid_at is null then
      return new;
    end if;
  end if;

  if new.net_amount <= 0 then
    return new;
  end if;

  v_type := public.cash_method_to_account_type(new.payment_method);
  v_account_id := public.cash_default_account_id(new.company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  end if;
  if v_account_id is null then
    return new;
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'رواتب');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by
  ) values (
    new.company_id, v_account_id, v_category_id, 'out', new.net_amount,
    'salary', new.id,
    'راتب شهر ' || to_char(new.salary_month, 'YYYY-MM'),
    new.notes,
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status text;
begin
  select status into v_status
    from public.sales
   where id = new.sale_id;

  -- A payment recorded on a draft waits for the confirmation. The trigger in
  -- section 4 records it then.
  if v_status is distinct from 'confirmed' then
    return new;
  end if;

  perform public.cash_record_sale_payment(
    new.company_id, new.sale_id, new.id, new.amount, new.payment_method,
    new.created_by
  );

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_return()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_total    numeric(15,4) := 0;
  v_account  uuid;
  v_category uuid;
begin
  -- Only cash leaves the drawer. A card refund, a credit note and "no refund"
  -- are not cash movements.
  if new.refund_method is distinct from 'cash' then
    return null;
  end if;

  -- One refund per return, whatever brings us here.
  if exists (
    select 1 from public.cash_transactions where sale_return_id = new.id
  ) then
    return null;
  end if;

  -- The cash part only: what was collected and not yet given back.
  v_total := coalesce(new.cash_refund_amount, 0);

  if v_total <= 0 then
    return null;
  end if;

  v_account := public.cash_default_account_id(new.company_id, 'cash');
  if v_account is null then
    -- No cash account in this company: nothing to move.
    return null;
  end if;

  v_category := public.cash_category_id(new.company_id, 'استرداد نقدي');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by,
    sale_return_id, transaction_date
  ) values (
    new.company_id,
    v_account,
    v_category,
    'out',
    v_total,
    'sale_return',
    new.id,
    'استرداد نقدي لمرتجع',
    'مرتجع نقدي',
    coalesce(new.created_by, auth.uid()),
    new.id,
    now()
  );

  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_return_card()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_total    numeric(15,4) := 0;
  v_account  uuid;
  v_category uuid;
begin
  if new.refund_method is distinct from 'card' then
    return null;
  end if;

  if exists (
    select 1 from public.cash_transactions where sale_return_id = new.id
  ) then
    return null;
  end if;

  v_total := coalesce(new.cash_refund_amount, 0);

  if v_total <= 0 then
    return null;
  end if;

  v_account := public.cash_ensure_account(new.company_id, 'card');
  if v_account is null then
    raise exception using
      errcode = 'P0001',
      message = 'card_account_missing',
      detail  = format('No card account for company %s.', new.company_id),
      hint    = 'اعمل حساب بطاقة من الخزنة قبل استرداد مبلغ بالبطاقة.';
  end if;

  v_category := public.cash_category_id(new.company_id, 'استرداد بالبطاقة');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by,
    sale_return_id, transaction_date
  ) values (
    new.company_id,
    v_account,
    v_category,
    'out',
    v_total,
    'sale_return',
    new.id,
    'استرداد بالبطاقة لمرتجع',
    'مرتجع بالبطاقة',
    coalesce(new.created_by, auth.uid()),
    new.id,
    now()
  );

  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_from_supplier_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type        text;
  v_account_id  uuid;
  v_category_id uuid;
begin
  v_type := public.cash_method_to_account_type(coalesce(new.payment_method, 'cash'));

  v_account_id := public.cash_default_account_id(new.company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = v_type || '_account_missing',
      detail  = format(
        'الدفعة بطريقة %s محتاجة حساب خزنة من نوع %s، والشركة %s ماعندهاش حساب بالشكل ده.',
        coalesce(new.payment_method, 'cash'), v_type, new.company_id
      ),
      hint    = 'شغّل ensure_cash_accounts للشركة، أو أضف حساب خزنة من النوع ده من شاشة الخزنة.';
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'دفعة مورد');

  insert into public.cash_transactions (
    company_id,
    account_id,
    category_id,
    direction,
    amount,
    source_type,
    source_id,
    reference,
    recorded_by
  ) values (
    new.company_id,
    v_account_id,
    v_category_id,
    'out',
    new.amount,
    'supplier_payment',
    new.id,
    coalesce(new.reference, 'دفعة مورد'),
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_on_sale_confirm()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_leg  record;
  v_legs int := 0;
begin
  for v_leg in
    select id, company_id, sale_id, amount, payment_method, created_by
      from public.sale_payments
     where sale_id = new.id
     order by created_at, id
  loop
    perform public.cash_record_sale_payment(
      v_leg.company_id, v_leg.sale_id, v_leg.id, v_leg.amount,
      v_leg.payment_method, v_leg.created_by
    );
    v_legs := v_legs + 1;
  end loop;

  if v_legs = 0 and new.paid_amount > 0 then
    raise exception using
      errcode = 'P0001',
      message = 'SALE_PAYMENT_LEGS_MISSING',
      detail  = format('Sale %s has paid_amount %s and no sale_payments rows. Refusing to book it as cash.', new.id, new.paid_amount),
      hint    = 'اكتب أرجل الدفع على الفاتورة (طريقة ومبلغ كل دفعة) قبل التأكيد.';
  end if;

  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_reverse_return_cancel()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.cash_reverse_source(
    new.company_id,
    'sale_return',
    new.id,
    'إلغاء مرتجع — عكس الاسترداد',
    auth.uid()
  );
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_reverse_sale_cancel()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.cash_reverse_source(
    new.company_id,
    'sale',
    new.id,
    'إلغاء فاتورة — عكس التحصيل',
    auth.uid()
  );
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_transactions_fill_treasury()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_treasury public.treasuries%rowtype;
begin
  if new.treasury_id is null then
    -- 1) خزنة الحساب نفسه. cash_account_id فريد، فهي بتاعة الحساب بالظبط.
    if new.account_id is not null then
      select * into v_treasury
        from public.treasuries t
       where t.company_id = new.company_id
         and t.cash_account_id = new.account_id
       order by t.is_active desc, t.created_at
       limit 1;
    end if;

    -- 2) خزنة main بتاعة فرع الحركة.
    if v_treasury.id is null and new.branch_id is not null then
      select * into v_treasury
        from public.treasuries t
       where t.company_id = new.company_id
         and t.branch_id = new.branch_id
         and t.kind = 'main'
       order by t.is_active desc, t.created_at
       limit 1;
    end if;

    -- 3) خزنة main بتاعة الشركة.
    if v_treasury.id is null then
      select * into v_treasury
        from public.treasuries t
       where t.company_id = new.company_id
         and t.kind = 'main'
       order by t.is_active desc, t.created_at
       limit 1;
    end if;

    -- مفيش خزنة خالص: نسيبها NULL، الإدراج بيكمل عادي.
    new.treasury_id := v_treasury.id;
  end if;

  -- الفرع من الخزنة اللي اتحددت، سواء كانت موجودة أصلًا أو اتختارت هنا.
  if new.branch_id is null and new.treasury_id is not null then
    select t.branch_id into new.branch_id
      from public.treasuries t
     where t.id = new.treasury_id;
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_cash_transactions_require_open_shift()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_account_type   text;
  v_actor          uuid;
  v_shift_id       uuid;
  v_shift_day      date;
  v_today          date;
  v_tz             text;
  v_require_close  boolean := false;
  v_cashier_id     uuid;
begin
  -- 1) إصلاح أو import بيوقف الحارس لنفس الـtransaction. الأول خالص، قبل أي فحص.
  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- 2) الدرج بس. حركة بطاقة أو بنك أو إنستاباي مش بتتحسب على وردية أصلاً.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = new.company_id;
  v_tz    := coalesce(v_tz, 'Africa/Cairo');
  v_today := (now() at time zone v_tz)::date;

  -- 3) إعداد الشركة: إلزام إغلاق الوردية. مفيش صف إعدادات = مقفول (الافتراضي).
  select coalesce(cs.require_shift_close, false)
    into v_require_close
    from public.company_settings cs
   where cs.company_id = new.company_id;
  v_require_close := coalesce(v_require_close, false);

  -- 4) الوردية جاية من العميل: بنفحصها بدل ما نصدّقها.
  if new.shift_id is not null then
    select s.id,
           coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
      into v_shift_id, v_shift_day
      from public.shifts s
     where s.id = new.shift_id
       and s.company_id = new.company_id
       and s.user_id = v_actor
       and s.status = 'open';

    if v_shift_id is null then
      -- وردية مش بتاعته أو مش مفتوحة: في الوضع المشدّد دي غلطة، وفي الوضع
      -- المرن بنتجاهلها ونربط الوردية الصح بنفسنا تحت.
      if v_require_close then
        raise exception using
          errcode = 'P0001',
          message = 'shift_required',
          detail  = 'A cash movement sent a shift that is not this person''s open shift in this company.',
          hint    = 'Open a shift first, then repeat the operation.';
      end if;
      new.shift_id := null;
    elsif v_shift_day is not null and v_shift_day < v_today then
      if v_require_close then
        raise exception using
          errcode = 'P0001',
          message = 'shift_previous_day_open',
          detail  = format('The shift sent belongs to %s, which is before today (%s).', v_shift_day, v_today),
          hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
      end if;
      -- مرن: الحركة بتتربط بنفس الوردية القديمة، والتنبيه في الشاشة بيقفلها.
      return new;
    else
      return new;
    end if;
  end if;

  -- 5) مفيش وردية صالحة في الطلب: نربط وردية صاحب الحركة المفتوحة.
  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is not null then
    if v_shift_day is not null and v_shift_day < v_today and v_require_close then
      raise exception using
        errcode = 'P0001',
        message = 'shift_previous_day_open',
        detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
        hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
    end if;
    new.shift_id := v_shift_id;
    return new;
  end if;

  -- 6) مفيش وردية خالص.
  if v_require_close then
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it has no open shift.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  -- 7) الوضع المرن: بنفتح وردية للكاشير. القفل الاستشاري بيمنع إن عمليتين
  --    متزامنتين (فاتورة وحركة كاش تانية) يفتحوا ورديتين لنفس الشخص؛
  --    والفهرس الفريد `uniq_shifts_open_per_user` هو الحاجز الأخير لو حصل
  --    سباق بره المسار ده.
  perform pg_advisory_xact_lock(
    hashtext('shift_auto_open:' || new.company_id::text || ':' || coalesce(v_actor::text, '?'))
  );

  select s.id
    into v_shift_id
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is not null then
    new.shift_id := v_shift_id;
    return new;
  end if;

  select cm.id into v_cashier_id
    from public.company_members cm
   where cm.company_id = new.company_id
     and cm.user_id = v_actor
     and cm.is_active
   order by (cm.role = 'owner') desc
   limit 1;

  if v_cashier_id is null then
    -- مستخدم مش عضو في الشركة: مينفعش نفتح وردية باسمه. نفس رسالة الأول.
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it is not an active member of this company.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  -- الوردية على مستوى الشركة (branch_id فاضي): نفس الخزنة الرئيسية اللي
  -- شاملة الفروع، ومفيش عمود فرع على cash_accounts أصلاً.
  insert into public.shifts (
    company_id, branch_id, cashier_id, user_id, opening_balance, opening_float,
    business_date, status, notes
  ) values (
    new.company_id, null, v_cashier_id, v_actor, 0, 0,
    v_today, 'open', 'وردية اتفتحت تلقائيًا مع أول حركة كاش'
  )
  returning id into v_shift_id;

  new.shift_id := v_shift_id;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_companies_seed_cash()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.seed_cash_for_company(new.id);
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_enforce_company_member_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_max  int;
  v_used int;
begin
  select c.max_users into v_max from public.companies c where c.id = new.company_id;
  if v_max is null then
    return new;
  end if;

  select count(*) into v_used
    from public.company_members m
   where m.company_id = new.company_id and m.is_active;

  if v_used >= v_max then
    raise exception 'company_user_limit_reached: الشركة وصلت حد المستخدمين (%)', v_max
      using errcode = '23514';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_log_successful_login()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.last_sign_in_at is not null
     and (old.last_sign_in_at is null or new.last_sign_in_at > old.last_sign_in_at) then
    insert into public.login_events (user_id, email, success, reason, ip, user_agent)
    values (new.id, new.email, true, 'sign_in',
            nullif(current_setting('request.headers', true)::json->>'x-forwarded-for', '')::inet,
            nullif(current_setting('request.headers', true)::json->>'user-agent', ''));
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_revoke_devices_on_mfa_removed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  begin
    -- لو ما بقاش للحساب أي عامل موثّق، كل الأجهزة الموثوقة تُلغى
    if not exists (
      select 1 from auth.mfa_factors f
       where f.user_id = old.user_id and f.status = 'verified'
    ) then
      update public.admin_trusted_devices
         set revoked_at = now(), revoked_reason = 'mfa_disabled'
       where user_id = old.user_id and revoked_at is null;
      delete from public.admin_session_elevations where user_id = old.user_id;
    end if;
  exception when others then
    null;
  end;
  return old;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_revoke_devices_on_password_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  begin
    if new.encrypted_password is distinct from old.encrypted_password then
      update public.admin_trusted_devices
         set revoked_at = now(), revoked_reason = 'password_changed'
       where user_id = new.id and revoked_at is null;
      delete from public.admin_session_elevations where user_id = new.id;
    end if;
  exception when others then
    null;   -- لا نُفشل عملية المصادقة أبدًا بسبب هذا الإجراء
  end;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_sale_return_check_ceiling()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_item      record;
  v_sold      numeric(15,4);
  v_returned  numeric(15,4);
  v_available numeric(15,4);
begin
  for v_item in
    select product_id,
           sum(
             coalesce(quantity, 0)
               * public.unit_conversion_factor(product_id, unit_id)
           ) as quantity
      from public.sale_return_items
     where return_id = new.id
     group by product_id
  loop
    select coalesce(sum(
             si.quantity
               * public.unit_conversion_factor(si.product_id, si.unit_id)
           ), 0)
      into v_sold
      from public.sale_items si
      join public.sales s on s.id = si.sale_id
     where si.company_id  = new.company_id
       and si.product_id  = v_item.product_id
       and s.status       = 'confirmed';

    if v_sold <= 0 then
      continue;
    end if;

    select coalesce(sum(
             sri.quantity
               * public.unit_conversion_factor(sri.product_id, sri.unit_id)
           ), 0)
      into v_returned
      from public.sale_return_items sri
      join public.sale_returns sr on sr.id = sri.return_id
     where sr.company_id  = new.company_id
       and sri.product_id = v_item.product_id
       and sr.status      = 'confirmed'
       and sr.id         <> new.id;

    v_available := v_sold - v_returned;

    if v_item.quantity > v_available then
      raise exception
        'exceeds remaining returnable quantity (product %, available %)',
        v_item.product_id, v_available
        using errcode = 'check_violation';
    end if;
  end loop;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trg_sales_reps_set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at := now();
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trigger_audit_companies()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF (TG_OP = 'UPDATE') THEN
        IF OLD.is_active IS DISTINCT FROM NEW.is_active THEN
            PERFORM public.log_audit_event(
                CASE WHEN NEW.is_active THEN 'تفعيل شركة' ELSE 'إيقاف شركة' END,
                'company', 
                NEW.id, 
                NEW.name, 
                NEW.suspension_reason, -- السبب
                jsonb_build_object('is_active', OLD.is_active),
                jsonb_build_object('is_active', NEW.is_active)
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trigger_audit_profiles()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF (TG_OP = 'UPDATE') THEN
        IF OLD.is_platform_admin IS DISTINCT FROM NEW.is_platform_admin THEN
            PERFORM public.log_audit_event(
                'تغيير صلاحية أدمن',
                'user', 
                NEW.user_id, 
                NEW.full_name,
                NULL,
                jsonb_build_object('is_platform_admin', OLD.is_platform_admin),
                jsonb_build_object('is_platform_admin', NEW.is_platform_admin)
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trigger_new_subscription_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company text;
  v_plan    text;
  v_message text;
begin
  if new.status is distinct from 'pending' then
    return new;
  end if;

  select name into v_company from public.companies where id = new.company_id;
  select label into v_plan from public.subscription_plans where id = new.plan_id;

  v_message := 'شركة ' || coalesce(v_company, 'غير معروفة') || ' بدأت دفع تجديد'
            || coalesce(' — ' || v_plan, '')
            || ' · ' || to_char(new.amount, 'FM999999990.##') || ' ج.م';

  insert into public.admin_notifications (title, message, type, kind, entity_id, entity_table, action_url)
  values ('دفعة بانتظار التحقق', v_message, 'payment', 'payment', new.id, 'subscription_payments', '/subscriptions');

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.trigger_new_support_ticket()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company text;
  v_kind    text := 'support';
  v_title   text;
  v_message text;
  v_row     jsonb := to_jsonb(new);
begin
  select name into v_company from public.companies where id = new.company_id;

  if nullif(v_row->>'plan_id', '') is not null or new.subject ilike '%تجديد%' then
    v_kind := 'renewal';
  end if;

  if v_kind = 'renewal' then
    v_title   := 'طلب تجديد اشتراك';
    v_message := 'شركة ' || coalesce(v_company, 'غير معروفة') || ' طلبت تجديد الاشتراك — ' || new.subject;
  else
    v_title   := 'تذكرة دعم جديدة';
    v_message := 'شركة ' || coalesce(v_company, 'غير معروفة') || ' أرسلت تذكرة: ' || new.subject;
  end if;

  insert into public.admin_notifications (title, message, type, kind, entity_id, entity_table, action_url)
  values (v_title, v_message, v_kind, v_kind, new.id, 'support_tickets', '/support?ticket=' || new.id::text);

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.unit_conversion_factor(p_product_id uuid, p_unit_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_base_unit uuid;
  v_factor    numeric;
begin
  if p_product_id is null or p_unit_id is null then
    return 1::numeric;
  end if;

  select default_unit_id into v_base_unit
    from public.products
   where id = p_product_id;

  if v_base_unit is null or p_unit_id = v_base_unit then
    return 1::numeric;
  end if;

  select conversion_factor into v_factor
    from public.product_units
   where product_id = p_product_id
     and unit_id = p_unit_id;

  return coalesce(v_factor, 1::numeric);
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.update_purchase_paid_amount(p_purchase_id uuid, p_new_amount numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company      uuid;
  v_old_amount   numeric;
  v_old_payment  uuid;
  v_new_payment  uuid;
  v_shift_id     uuid;
  v_shift_status text;
  v_movement_id  uuid;
begin
  if p_new_amount is null or p_new_amount < 0 then
    raise exception using
      errcode = 'check_violation',
      message = 'invalid_paid_amount',
      detail  = 'paid amount must be zero or more';
  end if;

  select p.company_id, p.paid_amount
    into v_company, v_old_amount
    from public.purchases p
   where p.id = p_purchase_id
   for update;

  if v_company is null then
    raise exception using
      errcode = 'no_data_found',
      message = 'purchase_not_found';
  end if;

  if not public.has_company_role(v_company, array['owner', 'admin']) then
    raise exception using
      errcode = '42501',
      message = 'not allowed to change a purchase paid amount';
  end if;

  -- دفعة الإنشاء (لو موجودة).
  select sp.id
    into v_old_payment
    from public.supplier_payments sp
   where sp.purchase_id = p_purchase_id
     and sp.notes = 'دفعة عند الإنشاء'
   order by sp.created_at
   limit 1;

  if v_old_payment is not null then
    -- وردية مقفولة → مفيش تعديل. نفس سياسة كل حركة كاش.
    for v_movement_id, v_shift_id in
      select ct.id, ct.shift_id
        from public.cash_transactions ct
       where ct.source_type = 'supplier_payment'
         and ct.source_id = v_old_payment
    loop
      if v_shift_id is not null then
        select s.status into v_shift_status
          from public.shifts s
         where s.id = v_shift_id;

        if coalesce(v_shift_status, 'closed') = 'closed' then
          raise exception using
            errcode = 'check_violation',
            message = 'shift_closed_amount_locked',
            detail  = 'The initial payment sits on a closed shift.',
            hint    = 'اعكس الدفعة وسجّل واحدة جديدة بدل تعديل المبلغ.';
        end if;
      end if;
    end loop;

    -- الحركة الأول: بعد مسحها الدفعة بقت من غير كاش، فحارس الحذف بيعديها.
    delete from public.cash_transactions
     where source_type = 'supplier_payment'
       and source_id = v_old_payment;

    delete from public.supplier_payments where id = v_old_payment;
  end if;

  if p_new_amount > 0 then
    insert into public.supplier_payments (
      company_id, supplier_id, purchase_id, amount, payment_method,
      payment_date, notes, created_by
    )
    select p.company_id, p.supplier_id, p.id, p_new_amount,
           coalesce(p.payment_method, 'cash'),
           coalesce(p.purchase_date, current_date),
           'دفعة عند الإنشاء',
           auth.uid()
      from public.purchases p
     where p.id = p_purchase_id
    returning id into v_new_payment;
  end if;

  update public.purchases
     set paid_amount = p_new_amount
   where id = p_purchase_id;

  return jsonb_build_object(
    'purchase_id',  p_purchase_id,
    'old_amount',   coalesce(v_old_amount, 0),
    'new_amount',   p_new_amount,
    'payment_id',   v_new_payment
  );
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.update_sale_draft(p_sale_id uuid, p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_status text;
  v_item   jsonb;
  v_pay    jsonb;
  v_qty    numeric(15,4);
  v_price  numeric(15,4);
  v_leg    numeric(15,4);
  v_sum    numeric(15,4) := 0;
  v_paid   numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  select status into v_status
    from public.sales
   where id = p_sale_id;

  if v_status is null then
    raise exception 'Sale % not found', p_sale_id using errcode = 'P0002';
  end if;
  if v_status <> 'draft' then
    raise exception 'Only a draft sale can be edited (sale % is %)',
      p_sale_id, v_status
      using errcode = 'check_violation';
  end if;

  -- paid_amount, discount and tax_amount go to zero first. The total is
  -- recomputed from the item rows on every statement, and while the items are
  -- being rewritten the subtotal passes through zero: a discount left in place
  -- would make the total negative and fail sales_total_non_negative.
  update public.sales
     set branch_id      = p_branch_id,
         customer_id    = p_customer_id,
         sale_date      = coalesce(p_sale_date, sale_date),
         discount       = 0,
         tax_amount     = 0,
         paid_amount    = 0,
         invoice_number = nullif(btrim(coalesce(p_invoice_number, '')), ''),
         notes          = nullif(btrim(coalesce(p_notes, '')), '')
   where id = p_sale_id;

  delete from public.sale_items where sale_id = p_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    if nullif(v_item->>'unit_id', '') is null then
      raise exception 'VALIDATION_FAILED: unit_id مطلوب في كل بند (product=%)',
        v_item->>'product_id'
        using errcode = 'P0001';
    end if;

    -- حدود السعر للصنف (بند 7): نفس قاعدة شاشة البيع.
    perform public.assert_sale_item_price(
      p_company_id,
      (v_item->>'product_id')::uuid,
      nullif(v_item->>'unit_id', '')::uuid,
      v_price
    );

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      p_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- The discount and the tax come back now that the subtotal is correct.
  update public.sales
     set discount   = coalesce(p_discount, 0),
         tax_amount = coalesce(p_tax_amount, 0)
   where id = p_sale_id;

  -- The legs are rewritten, not appended: the draft has not been confirmed, so
  -- none of them produced a cash movement yet.
  delete from public.sale_payments where sale_id = p_sale_id;

  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      p_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid(),
      -- The shift the client says the money belongs to. The guard on
      -- cash_transactions checks it before it is used.
      nullif(btrim(coalesce(v_pay->>'shift_id', '')), '')::uuid
    );

    v_sum := v_sum + v_leg;
  end loop;

  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  -- منع البيع الآجل (إعداد الشركة allow_credit_sale): الباقي على العميل
  -- ممنوع لما الإعداد مقفول. الفحص هنا — بعد إدخال البنود وضبط الخصم
  -- والضريبة، لأن الإجمالي بيتحسب منهم — وقبل أي كتابة على paid_amount.
  -- الفحص في السيرفر مش في الواجهة، فأي عميل قديم أو نداء مباشر بيخضع له.
  if coalesce(v_paid, 0) < coalesce((select s.total from public.sales s where s.id = p_sale_id), 0)
     and not coalesce((select cs.allow_credit_sale
                         from public.company_settings cs
                        where cs.company_id = p_company_id), true)
  then
    raise exception 'البيع الآجل مقفول في إعدادات الشركة'
      using errcode = '42501';
  end if;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = p_sale_id;
  end if;

  return p_sale_id;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.update_updated_at_column()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    -- التحقق من وجود العمود updated_at في الجدول الحالي
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = TG_TABLE_NAME
        AND column_name = 'updated_at'
    ) THEN
        NEW.updated_at = NOW();
    END IF;
    RETURN NEW;
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.validate_sale_return_item_quantity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_original      numeric(15,4);
  v_original_unit uuid;
  v_original_base numeric(15,4);
  v_returned_base numeric(15,4);
  v_new_base      numeric(15,4);
begin
  -- A standalone return has no original line to compare with (the "return any
  -- product" feature); the company-wide ceiling still covers it.
  if new.sale_item_id is null then
    return new;
  end if;

  select quantity, unit_id
    into v_original, v_original_unit
    from public.sale_items
   where id = new.sale_item_id
     and company_id = new.company_id;

  if not found then
    raise exception 'Original sale item not found'
      using errcode = '23503';
  end if;

  v_original_base := coalesce(v_original, 0)
    * public.unit_conversion_factor(new.product_id, v_original_unit);
  v_new_base := coalesce(new.quantity, 0)
    * public.unit_conversion_factor(new.product_id, new.unit_id);

  select coalesce(sum(
           sri.quantity
             * public.unit_conversion_factor(sri.product_id, sri.unit_id)
         ), 0)
    into v_returned_base
    from public.sale_return_items sri
    join public.sale_returns sr on sr.id = sri.return_id
   where sri.sale_item_id = new.sale_item_id
     and sr.status <> 'cancelled'
     and sri.id <> new.id;

  if v_returned_base + v_new_base > v_original_base + 0.0001 then
    raise exception
      'exceeds remaining returnable quantity (% available, in the product''s base unit)',
      (v_original_base - v_returned_base)
      using errcode = '23514';
  end if;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.void_invoice_atomic(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_inv RECORD;
    v_item JSONB;
    v_sign INTEGER;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN
        RAISE EXCEPTION 'No tenant' USING errcode='P0001';
    END IF;

    IF NOT is_my_admin() THEN
        RAISE EXCEPTION 'Only admins can void invoices' USING errcode='P0003';
    END IF;

    IF p_invoice_id IS NULL THEN
        RAISE EXCEPTION 'invoice id required' USING errcode='P0004';
    END IF;

    SELECT * INTO v_inv FROM invoices
     WHERE id = p_invoice_id
       AND tenant_id = v_tenant
       AND deleted_at IS NULL
     FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice not found' USING errcode='P0001';
    END IF;

    IF v_inv.status = 'voided' THEN
        RETURN jsonb_build_object('success', true, 'id', p_invoice_id, 'deduplicated', true);
    END IF;

    IF v_inv.status = 'held' THEN
        UPDATE invoices
           SET status = 'voided',
               voided_at = NOW(),
               voided_by = auth.uid(),
               updated_at = NOW()
         WHERE id = p_invoice_id;
        RETURN jsonb_build_object('success', true, 'id', p_invoice_id, 'wasHeld', true);
    END IF;

    v_sign := CASE
        WHEN v_inv.type = 'sale'            THEN  1
        WHEN v_inv.type = 'purchase'        THEN -1
        WHEN v_inv.type = 'return_sale'     THEN -1
        WHEN v_inv.type = 'return_purchase' THEN  1
        ELSE 0
    END;

    IF v_sign <> 0 AND jsonb_typeof(v_inv.items) = 'array' THEN
        FOR v_item IN
            SELECT * FROM jsonb_array_elements(v_inv.items)
            ORDER BY COALESCE(value->>'productId', value->>'product_id')
        LOOP
            PERFORM apply_stock_delta(
                (COALESCE(v_item->>'productId', v_item->>'product_id'))::uuid,
                COALESCE(v_item->>'unitName', v_item->>'unit_name'),
                v_sign * (COALESCE((v_item->>'quantity')::numeric, 0)),
                'correction',
                p_invoice_id, 'invoice_void', 'فاتورة ملغاة',
                v_inv.device_id
            );
        END LOOP;
    END IF;

    IF v_inv.customer_id IS NOT NULL AND v_inv.type IN ('sale','return_sale') THEN
        IF v_inv.type = 'sale' THEN
            UPDATE parties
               SET balance = ROUND(balance + v_inv.remaining + v_inv.used_balance, 3),
                   updated_at = NOW()
             WHERE id = v_inv.customer_id AND tenant_id = v_tenant;
        ELSE
            UPDATE parties
               SET balance = ROUND(balance - v_inv.total, 3),
                   updated_at = NOW()
             WHERE id = v_inv.customer_id AND tenant_id = v_tenant;
        END IF;
    END IF;

    IF v_inv.supplier_id IS NOT NULL AND v_inv.type IN ('purchase','return_purchase') THEN
        IF v_inv.type = 'purchase' THEN
            UPDATE parties
               SET balance = ROUND(balance - (v_inv.total - v_inv.paid), 3),
                   updated_at = NOW()
             WHERE id = v_inv.supplier_id AND tenant_id = v_tenant;
        ELSE
            UPDATE parties
               SET balance = ROUND(balance + v_inv.total, 3),
                   updated_at = NOW()
             WHERE id = v_inv.supplier_id AND tenant_id = v_tenant;
        END IF;
    END IF;

    UPDATE invoices
       SET status = 'voided',
           voided_at = NOW(),
           voided_by = auth.uid(),
           updated_at = NOW()
     WHERE id = p_invoice_id;

    RETURN jsonb_build_object('success', true, 'id', p_invoice_id);
END;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.warehouses_single_default()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.is_default then
    update public.warehouses
       set is_default = false, updated_at = now()
     where company_id = new.company_id
       and branch_id  = new.branch_id
       and id <> new.id
       and is_default;
  end if;
  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.write_sale_balance_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.status <> 'confirmed'
     or new.customer_id is null
     or new.balance_snapshot_at is not null then
    return new;
  end if;

  begin
    perform public.recompute_sale_balance_snapshot(new.id);
  exception
    when others then
      -- الفشل مش بيمنع البيع، بس مفيش صمت: التحذير بيتسجل في لوج Postgres
      -- برقم الفاتورة وكود الخطأ ونصه.
      raise warning
        'write_sale_balance_snapshot: snapshot فشل للفاتورة % (SQLSTATE %): %',
        new.id, sqlstate, sqlerrm;
  end;

  return new;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.zz_ensure_cash_accounts_on_company()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.ensure_cash_accounts(new.id);
  perform public.ensure_main_treasury(new.id);
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.zz_gl_seed_advance_account()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.gl_ensure_advance_account(new.id);
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.zz_gl_seed_cash_movement_accounts()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.gl_ensure_cash_movement_accounts(new.id);
  return null;
end;
$function$


-- ==========

CREATE OR REPLACE FUNCTION public.zz_gl_seed_chart_on_company()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public._gl_seed_chart_core(new.id);
  return null;
end;
$function$

