-- 202612250001_uncollected_per_invoice_credits.sql
--
-- «متبقي» في شاشة الفواتير كان بيطلع 0.00 وفيه فواتير عليها فلوس، وتقرير
-- ملخص المبيعات كان بيطلع نفس الصفر.
--
-- الشكل اللي اتشاف (شركة QA Load Test، ديسمبر 2026): 22 فاتورة مؤكدة، مبيعات
-- 1,752.00، مدفوع 1,588.00، الكارت «متبقي 0.00» وجنبه «متبقي 4 فواتير»، وجدول
-- الفواتير نفسه فيه 3 فواتير صافي مستحقها 64.00 (30 + 17 + 17).
--
-- السبب: الدالة كانت بتجمع مستحق الفواتير بـ(total − paid_amount) وبس — من غير
-- مرتجعات الفاتورة نفسها — وبعدين تخصم **كل** إشعارات دائنة الشركة/الفرع/
-- الفترة من الإجمالي ده. الإشعار الدائن رصيد عند عميل، ومش دين على عميل تاني،
-- ففي الشركة دي 450.00 إشعارات (أصحابها عملاء أرصدتهم سالبة ومش عليهم الفواتير
-- دي) مسحت 64.00 كان مستحق فعلاً على 3 عملاء تانيين، والنتيجة اتقصت عند صفر.
--
-- وكمان عدّاد «فواتير عليها متبقي» كان بيتحسب من التعبير الخام (4)، فالكارت كان
-- بيقول «متبقي 4 فواتير» جنب 0.00 — رقم من تعريف وعدّاد من تعريف تاني.
--
-- الإصلاح: مستحق كل فاتورة على حدة = الإجمالي − المدفوع − الجزء الدائن من
-- مرتجعاتها المؤكدة، بحد أدنى صفر — نفس معادلة `remainingForSale` في
-- lib/features/sales/domain/sale_paid_totals.dart اللي عمود «صافي المستحق» في
-- جدول الفواتير بيستخدمها. «المدفوع» هنا = الأعلى بين `paid_amount` ومجموع
-- `sale_payments`، برضه زي الشاشة (`paidTotalsBySale`).
--
-- النتيجة: الكارت = مجموع العمود اللي تحته بالظبط، والعدّاد من نفس التعبير.
-- الإشعار الدائن بيخصم من فاتورته هو؛ ولو مش مربوط بفاتورة (sale_id فاضي)
-- مكانه رصيد العميل وكشف حسابه، مش «غير محصل على الفواتير».
--
-- المفاتيح في الرد زي ما هي (عشان الشاشة القديمة ما تتكسرش):
--   uncollected_total  = الصافي بعد الإشعارات المطبَّقة على فواتيرها
--   uncollected_gross  = المستحق قبل الإشعارات (Σ max(total − paid, 0))
--   credit_notes_total = الجزء اللي اتخصم فعلاً (gross − الصافي)
--   credit_notes_applied = true دايمًا: مفيش بقى «خصم عام» يتوقف
--   invoices_with_due  = عدد الفواتير اللي صافي مستحقها > 0

create or replace function public.sales_uncollected_total(
  p_company_id uuid,
  p_branch_id uuid default null,
  p_status text default null,
  p_payment_status text default null,
  p_from timestamptz default null,
  p_to timestamptz default null,
  p_customer_id uuid default null,
  p_customer_ids uuid[] default null,
  p_invoice_search text default null
)
returns jsonb
language sql
stable
set search_path to 'public'
as $function$
  with scope as (
    select s.id, s.total, s.paid_amount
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
  payments as (
    select p.sale_id, sum(p.amount)::numeric as amount
      from public.sale_payments p
      join scope sc on sc.id = p.sale_id
     where p.company_id = p_company_id
     group by p.sale_id
  ),
  credits as (
    -- الجزء الدائن بس هو اللي بيقلل اللي على العميل؛ الجزء النقدي خرج من
    -- الخزنة فعلًا (نفس تعليق loadConfirmedReturnsBySale في التطبيق).
    select r.sale_id, sum(r.credit_amount)::numeric as amount
      from public.sale_returns r
      join scope sc on sc.id = r.sale_id
     where r.company_id = p_company_id
       and r.status = 'confirmed'
     group by r.sale_id
  ),
  per_invoice as (
    select sc.total,
           greatest(sc.paid_amount, coalesce(pay.amount, 0)) as paid,
           coalesce(cr.amount, 0) as credit
      from scope sc
      left join payments pay on pay.sale_id = sc.id
      left join credits cr on cr.sale_id = sc.id
  ),
  dues as (
    select coalesce(sum(greatest(total - paid, 0)), 0)::numeric as gross,
           coalesce(
             sum(least(credit, greatest(total - paid, 0))),
             0
           )::numeric as credits_applied,
           count(*) filter (where total - paid - credit > 0)::bigint
             as invoices_with_due
      from per_invoice
  )
  select jsonb_build_object(
           'uncollected_total', greatest(d.gross - d.credits_applied, 0),
           'uncollected_gross', d.gross,
           'credit_notes_total', d.credits_applied,
           'credit_notes_applied', true,
           'invoices_with_due', d.invoices_with_due
         )
    from dues d;
$function$;
