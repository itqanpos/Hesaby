-- ============================================================================
-- Migration : 202612150127_gl_cash_other_movements.sql
-- Purpose   : باقي حركات الخزنة اللي مالهاش قيد: التحويل بين خزنتين، العهد،
--             والحركة اليدوية. (السلف اتعملت في 126.)
--
-- Depends on : 202612150126_gl_employee_advances.sql
--              (بيستخدم `gl_cash_code_for_cash_account` اللي اتعرفت هناك).
--
-- القرارات اللي الميجريشن ده بينفذها (من المالك، 2026-12-15)
--   1) التحويل بين خزنتين: قيد واحد للزوج كله، وبس لما الخزنتين على حسابين
--      مختلفين في الدفتر (1101 ↔ 1102). لو الاتنين على نفس الحساب مفيش قيد،
--      ومفيش قيد صفري.
--   2) العهد: حساب أصل جديد `1203 عهد وأمانات الموظفين`. خروج العهدة مدين
--      1203 / دائن النقدية، والاسترداد أو التوريد عكسها.
--   3) الحركة اليدوية: مفيش حركة من غير حساب مقابل. الحساب المقابل هنا
--      `1299 حركات خزنة غير مصنفة` عشان الدفتر يتوازن والرقم يبان للمراجعة
--      بدل ما يضيع. وللمراجعة: `gl_unclassified_cash_balance(company)`،
--      و`gl_unpaired_cash_movements` لأي حركة تحويل اتكتبت لوحدها.
--
-- ملاحظة أمانة
--   `transfer` و`custody_transfer_in/out` مسموحين في قيد
--   `cash_transactions_source_type_valid` لكن مفيش أي كاتب ليهم في الكود أو
--   الميجريشنز لحد النهارده. التريجرات هنا شغالة ومستنية أول كاتب، والاختبار
--   بيرحّل الحركتين بنفسه ويتأكد إن القيد اتكوّن.
--
-- Idempotent — نفس مفاتيح 126: القيد مربوط بـ(company, source_type, source_id).
-- Safe to re-run.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 0) تحقق من المتطلبات
-- ----------------------------------------------------------------------------
do $$
declare
  v_missing text[] := array[]::text[];
begin
  if to_regprocedure('public.gl_cash_code_for_cash_account(uuid,uuid)') is null then
    raise exception
      '202612150127 محتاج 202612150126 (gl_cash_code_for_cash_account مش موجود)'
      using errcode = '42883';
  end if;

  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'cash_transactions'
       and column_name = 'source_id'
  ) then
    v_missing := v_missing || 'cash_transactions.source_id';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'cash_accounts'
       and column_name = 'type'
  ) then
    v_missing := v_missing || 'cash_accounts.type';
  end if;
  if (select count(*) from unnest(v_missing) m) > 0 then
    raise exception '202612150127: missing columns: %',
      array_to_string(v_missing, ', ') using errcode = '42703';
  end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 1) أنواع القيود الجديدة في اليومية
-- ----------------------------------------------------------------------------
alter table public.gl_journal_entries
  drop constraint if exists gl_journal_entries_source_type_check;

alter table public.gl_journal_entries
  add constraint gl_journal_entries_source_type_check
  check (source_type in (
    'sale', 'sale_return', 'purchase', 'purchase_return',
    'customer_payment', 'supplier_payment', 'expense', 'payroll',
    'payroll_payment', 'stock_adjustment', 'opening', 'manual',
    'advance', 'payroll_advance_offset',
    'transfer', 'custody_transfer', 'cash_manual'
  ));

-- ----------------------------------------------------------------------------
-- 2) الحسابات الجديدة + الزرع للشركات الجديدة
-- ----------------------------------------------------------------------------
create or replace function public.gl_ensure_cash_movement_accounts(
  p_company_id uuid
)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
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
$function$;

revoke all on function public.gl_ensure_cash_movement_accounts(uuid)
  from public, anon, authenticated;

-- الشركات الموجودة
do $$
declare
  v_company uuid;
begin
  for v_company in select distinct company_id from public.gl_accounts loop
    perform public.gl_ensure_cash_movement_accounts(v_company);
  end loop;
end;
$$;

-- الشركات اللي هتتعمل بعد كده (zz_ عشان تشتغل بعد زرع الشجرة)
create or replace function public.zz_gl_seed_cash_movement_accounts()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  perform public.gl_ensure_cash_movement_accounts(new.id);
  return null;
end;
$function$;

revoke all on function public.zz_gl_seed_cash_movement_accounts()
  from public, anon, authenticated;

drop trigger if exists zz_gl_companies_seed_cash_movement_accounts on public.companies;
create trigger zz_gl_companies_seed_cash_movement_accounts
  after insert on public.companies
  for each row execute function public.zz_gl_seed_cash_movement_accounts();

-- ----------------------------------------------------------------------------
-- 3) باني القيود: الطرف المقابل حساب واحد، والنقدية على الناحية التانية
-- ----------------------------------------------------------------------------
create or replace function public.gl_other_cash_lines(
  p_company_id uuid,
  p_cash_account_id uuid,
  p_direction text,
  p_amount numeric,
  p_counterpart_code text,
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
$function$;

revoke all on function public.gl_other_cash_lines(uuid, uuid, text, numeric, text, text)
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4) العهد والحركة اليدوية: قيد لكل حركة (الطرف المقابل 1203 أو 1299)
-- ----------------------------------------------------------------------------
create or replace function public.gl_post_other_cash(p_cash_transaction_id uuid)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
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
    when 'custody_transfer_in', 'custody_transfer_out' then
      v_counterpart := '1203';
      v_source_type := 'custody_transfer';
      v_memo := 'عهدة موظف';
    when 'manual' then
      v_counterpart := '1299';
      v_source_type := 'cash_manual';
      v_memo := 'حركة خزنة يدوية';
    else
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
$function$;

revoke all on function public.gl_post_other_cash(uuid)
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 5) التحويل بين خزنتين: قيد واحد للزوج
--    القيد بيتعمل على الصف اللي بيقفل الزوج (بعد ما الطرف التاني يتكتب)،
--    ومفتاحه (transfer, source_id) فلو الاتنين حاولوا يترحّلوا بيتعمل قيد واحد.
--    الخزنتين على نفس حساب الدفتر → مفيش قيد خالص.
-- ----------------------------------------------------------------------------
create or replace function public.gl_post_cash_transfer(p_cash_transaction_id uuid)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_row       public.cash_transactions%rowtype;
  v_pair      public.cash_transactions%rowtype;
  v_out       public.cash_transactions%rowtype;
  v_in        public.cash_transactions%rowtype;
  v_code_out  text;
  v_code_in   text;
begin
  select * into v_row from public.cash_transactions
   where id = p_cash_transaction_id;
  if v_row.id is null or v_row.source_type is distinct from 'transfer' then
    return null;
  end if;
  if coalesce(v_row.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_row.company_id) then
    return null;
  end if;

  if v_row.source_id is null then
    -- مفيش مفتاح يربط الحركتين ببعض، فمش ممكن نعرف الطرف التاني.
    perform public.gl_record_error(
      v_row.company_id, 'transfer', v_row.id,
      'حركة تحويل من غير source_id — مش ممكن تتقفل مع طرفها');
    return null;
  end if;

  -- الطرف التاني: نفس الشركة ونفس source_id واتجاه معاكس.
  select * into v_pair
    from public.cash_transactions ct
   where ct.company_id = v_row.company_id
     and ct.source_type = 'transfer'
     and ct.source_id = v_row.source_id
     and ct.direction <> v_row.direction
     and ct.id <> v_row.id
   order by abs(extract(epoch from (ct.transaction_date - v_row.transaction_date))),
            ct.id
   limit 1;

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

  return public._gl_post_entry_core(
    v_row.company_id,
    coalesce(v_in.transaction_date, v_row.transaction_date, now()),
    'transfer',
    v_row.source_id,
    jsonb_build_array(
      jsonb_build_object('account', v_code_in, 'debit', v_in.amount, 'credit', 0,
                         'memo', 'تحويل وارد'),
      jsonb_build_object('account', v_code_out, 'debit', 0, 'credit', v_out.amount,
                         'memo', 'تحويل صادر')
    ),
    'تحويل بين خزنتين: ' || coalesce(v_row.reference, ''),
    null
  );
end;
$function$;

revoke all on function public.gl_post_cash_transfer(uuid)
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 6) التريجر الواحد للأنواع التلاتة (126 شايل advance لوحده)
-- ----------------------------------------------------------------------------
create or replace function public.gl_trigger_cash_other()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  begin
    if new.source_type = 'transfer' then
      perform public.gl_post_cash_transfer(new.id);
    else
      perform public.gl_post_other_cash(new.id);
    end if;
  exception when others then
    perform public.gl_record_error(new.company_id, new.source_type, new.id, sqlerrm);
  end;
  return null;
end;
$function$;

revoke all on function public.gl_trigger_cash_other()
  from public, anon, authenticated;

drop trigger if exists trg_gl_cash_other on public.cash_transactions;
create trigger trg_gl_cash_other
  after insert on public.cash_transactions
  for each row
  when (new.source_type in ('transfer', 'custody_transfer_in',
                            'custody_transfer_out', 'manual'))
  execute function public.gl_trigger_cash_other();

-- ----------------------------------------------------------------------------
-- 6b) تصحيح قيد خصم السلفة لو المبلغ اتغيّر بعد الدفع
--     في 126 القيد بيترحّل في لحظة `paid_at` بس. لو `advances_deducted` اتعدّل
--     بعد كده (تصحيح راتب، إعادة حساب)، القيد القديم بيفضل بالمبلغ القديم.
--     الحل: على التعديل بعد الدفع بنستبدل القيد (`gl_replace_source_entry`)
--     بنفس المصدر، ولو الخصم بقى صفر بنعكس القيد ونخلص.
--     إعادة تعريف الدالة والترايجر من 126 (نفس الكود، من غير أي تغيير في
--     منطق الترحيل الأول) — 126 متنفذ على الإنتاج، والتعديل ده هو اللي بيغطي
--     الحالة اللي مكنتش مغطاة.
-- ----------------------------------------------------------------------------
create or replace function public.gl_salary_advance_offset_lines(
  p_salary public.employee_salaries
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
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
$function$;

revoke all on function public.gl_salary_advance_offset_lines(public.employee_salaries)
  from public, anon, authenticated;

create or replace function public.gl_post_salary_advance_offset(p_salary_id uuid)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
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
$function$;

revoke all on function public.gl_post_salary_advance_offset(uuid)
  from public, anon, authenticated;

create or replace function public.gl_trigger_salary_advance_offset()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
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
$function$;

revoke all on function public.gl_trigger_salary_advance_offset()
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 7) المراجعة: رصيد غير المصنف + تحويلات من غير قيد
-- ----------------------------------------------------------------------------
create or replace function public.gl_unclassified_cash_balance(p_company_id uuid)
returns numeric
language sql
stable
security definer
set search_path to 'public'
as $function$
  select coalesce(sum(l.debit - l.credit), 0)
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where a.company_id = p_company_id
     and a.code = '1299'
     and e.status = 'posted';
$function$;

revoke all on function public.gl_unclassified_cash_balance(uuid)
  from public, anon, authenticated;

create or replace view public.gl_unpaired_cash_movements as
select ct.company_id,
       ct.id            as cash_transaction_id,
       ct.source_type,
       ct.source_id,
       ct.direction,
       ct.amount,
       ct.transaction_date
  from public.cash_transactions ct
 where ct.source_type = 'transfer'
   and not exists (
     select 1 from public.gl_journal_entries e
      where e.company_id = ct.company_id
        and e.source_type = 'transfer'
        and e.source_id is not distinct from ct.source_id
        and e.reversal_of is null
   );

revoke all on public.gl_unpaired_cash_movements from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 8) تحقق نهائي
-- ----------------------------------------------------------------------------
do $$
declare
  v_trigger int;
  v_charts  int;
  v_accs    int;
begin
  select count(*) into v_trigger
    from pg_trigger
   where not tgisinternal and tgname = 'trg_gl_cash_other';
  if v_trigger <> 1 then
    raise exception '202612150127: trg_gl_cash_other مش موجود';
  end if;

  select count(distinct company_id) into v_charts from public.gl_accounts;
  select count(distinct company_id) into v_accs
    from public.gl_accounts where code in ('1203', '1299');
  if v_accs < v_charts then
    raise exception
      '202612150127: 1203/1299 ناقصين في % من % شركة',
      v_charts - v_accs, v_charts;
  end if;
end;
$$;

commit;
