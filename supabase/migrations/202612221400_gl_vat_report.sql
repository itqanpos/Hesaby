-- ============================================================================
-- Migration : 202612221400_gl_vat_report.sql
-- Purpose   : تقرير ضريبة القيمة المضافة — قراءة بس، مفيش أي كتابة.
--
-- الأرقام بتيجي من مصدرين وبتتقارن:
--   1) الدفاتر: ضريبة المخرجات من الحساب 2101 (دائن - مدين)، وضريبة المدخلات
--      من 1401 (مدين - دائن)، على القيود السارية بس.
--   2) المستندات: ضريبة الفواتير المؤكدة في نفس الفترة (بيع، مرتجع بيع، شراء).
--   والفرق بينهم بيبان في التقرير — أي فرق معناه مستند مش مرحّل أو مرحّل غلط.
--
-- «القيود السارية»: الفلتر بيعتمد على **status** مش على reversal_of لوحده.
--   gl_reverse_entry بتحوّل القيد الأصلي لـstatus = 'reversed' وبيتسجل عليه
--   reversed_by، فالفلتر `status = 'posted'` بيشيل الأصل قبل ما فلتر
--   reversal_of يوصله، و`reversal_of is null` بيشيل قيد العكس. الاتنين
--   بيتشالوا، والمعاملة الملغية أثرها صفر — نفس سلوك gl_income_statement
--   و gl_balance_sheet بالحرف.
--   و`and e.reversed_by is null` اللي تحت **دفاع في العمق** بس: الشرط
--   status كفاية لوحده. اتقاس على الحي والفرق بين وجوده وغيابه **صفر** —
--   صافي الربح 821.9535 و −139.0000 زي ما هو في الحالتين.
--
-- ملاحظة: purchase_returns مفيهوش عمود ضريبة، فمرتجعات الشراء مش داخلة في
-- جانب المستندات؛ أثرها في الدفاتر بس.
-- ============================================================================

begin;

create or replace function public.gl_vat_report(
  p_company_id uuid,
  p_from       date,
  p_to         date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_output_gl      numeric(15,4) := 0;
  v_input_gl       numeric(15,4) := 0;
  v_sales_tax      numeric(15,4) := 0;
  v_sale_ret_tax   numeric(15,4) := 0;
  v_purch_tax      numeric(15,4) := 0;
  v_sales_count    int := 0;
  v_purch_count    int := 0;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'PERMISSION_DENIED: المستخدم مش عضو في الشركة'
      using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_from > p_to then
    raise exception 'VALIDATION_FAILED: الفترة مش صحيحة'
      using errcode = '22023';
  end if;

  -- 1) الدفاتر — ضريبة المخرجات (2101)
  select coalesce(sum(l.credit - l.debit), 0)
    into v_output_gl
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where a.company_id = p_company_id
     and a.code = '2101'
     and e.status = 'posted'
     and e.reversal_of is null
     and e.reversed_by is null
     and e.entry_date::date >= p_from
     and e.entry_date::date <= p_to;

  -- 1) الدفاتر — ضريبة المدخلات (1401)
  select coalesce(sum(l.debit - l.credit), 0)
    into v_input_gl
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where a.company_id = p_company_id
     and a.code = '1401'
     and e.status = 'posted'
     and e.reversal_of is null
     and e.reversed_by is null
     and e.entry_date::date >= p_from
     and e.entry_date::date <= p_to;

  -- 2) المستندات — فواتير البيع المؤكدة
  select coalesce(sum(s.tax_amount), 0), count(*)
    into v_sales_tax, v_sales_count
    from public.sales s
   where s.company_id = p_company_id
     and s.status = 'confirmed'
     and s.sale_date::date >= p_from
     and s.sale_date::date <= p_to;

  -- 2) المستندات — مرتجعات البيع المؤكدة
  select coalesce(sum(r.tax_amount), 0)
    into v_sale_ret_tax
    from public.sale_returns r
   where r.company_id = p_company_id
     and r.status = 'confirmed'
     and r.return_date >= p_from
     and r.return_date <= p_to;

  -- 2) المستندات — فواتير الشراء المؤكدة
  select coalesce(sum(p.tax_amount), 0), count(*)
    into v_purch_tax, v_purch_count
    from public.purchases p
   where p.company_id = p_company_id
     and p.status = 'confirmed'
     and p.purchase_date >= p_from
     and p.purchase_date <= p_to;

  return jsonb_build_object(
    'from',          p_from,
    'to',            p_to,
    'output_gl',     v_output_gl,
    'input_gl',      v_input_gl,
    'output_docs',   v_sales_tax - v_sale_ret_tax,
    'input_docs',    v_purch_tax,
    'net_due',       v_output_gl - v_input_gl,
    'output_gap',    v_output_gl - (v_sales_tax - v_sale_ret_tax),
    'input_gap',     v_input_gl - v_purch_tax,
    'sales_count',   v_sales_count,
    'purchase_count', v_purch_count
  );
end;
$function$;

comment on function public.gl_vat_report(uuid, date, date) is
  'تقرير ضريبة القيمة المضافة: المخرجات (2101) والمدخلات (1401) من الدفاتر، ومقارنة بضريبة الفواتير. قراءة فقط.';

revoke all on function public.gl_vat_report(uuid, date, date) from public, anon;
grant execute on function public.gl_vat_report(uuid, date, date) to authenticated;

-- ---------------------------------------------------------------------------
-- التحقق
-- ---------------------------------------------------------------------------
do $$
begin
  if to_regprocedure('public.gl_vat_report(uuid,date,date)') is null then
    raise exception 'gl_vat_report لسه مش موجود';
  end if;
  if not has_function_privilege('authenticated',
       'public.gl_vat_report(uuid,date,date)', 'execute') then
    raise exception 'gl_vat_report مش متاح للمستخدمين';
  end if;
  raise notice 'gl_vat_report جاهز: %', md5(pg_get_functiondef(
    'public.gl_vat_report(uuid,date,date)'::regprocedure));
end $$;

commit;

-- ============================================================================
-- ROLLBACK
-- ============================================================================
-- drop function if exists public.gl_vat_report(uuid, date, date);
-- ============================================================================
