-- 202612130058_uncollected_net_of_credit_notes.sql
--
-- «غير محصل على الفواتير» بقى صافي بعد الإشعارات الدائنة.
--
-- المشكلة: الدالة كانت بتجمع greatest(total - paid_amount, 0) على الفواتير
-- المؤكدة وبس. الإشعار الدائن (مرتجع refund_method = 'credit_note') بيخصم من
-- رصيد العميل ومش بيلمس أي فاتورة، فالرقم كان بيكبر بمقدار الإشعارات:
-- في شركة اختبار طلع 354,708.50 مقابل 354,603.50 في أرصدة العملاء، والفرق
-- 105.00 = 30 + 30 + 30 + 15 (أربعة إشعارات دائنة).
--
-- الإصلاح: نفس الفواتير، ناقص إشعارات دائنة مؤكدة على نفس الشركة/الفرع/الفترة
-- (ونفس العميل لو الفلتر محدد). الإشعار الدائن مش مدين على حد، فمكانه في
-- الخصم مش في المستحق.
--
-- بيرجّع كمان القيمتين الخام (uncollected_gross وcredit_notes_total) عشان
-- الشاشة تقدر تقول «منها إشعارات دائنة بقيمة كذا» بدل رقم مش مفسّر.
--
-- ملاحظة عن الحد الأقصى: الناتج بيتوقف عند صفر (مستحق سالب مش معنى). لو
-- الإشعارات الدائنة أكبر من المستحق كله، الرقم بيبقى 0 مش سالب.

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
    -- إشعارات دائنة مؤكدة: نفس القاعدة اللي التريجر بيستخدمها لما بيخصم من
    -- customers.balance (apply_sale_return_balance_on_insert).
    --
    -- return_date عمود date، والفلترة من/إلى timestamptz، فبنقارن بالتاريخ:
    -- حدود اليوم على الطرفين بتتحسب بتوقيت الجلسة (UTC) زي باقي التحويلات في
    -- القاعدة، والفرق ساعة واحدة على الأكثر عند حدود الفترة.
    select coalesce(sum(r.total), 0)::numeric as amount
      from public.sale_returns r
     where r.company_id = p_company_id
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
           'invoices_with_due', d.invoices_with_due
         )
    from dues d
    cross join credits c;
$function$;
