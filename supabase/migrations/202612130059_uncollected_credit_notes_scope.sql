-- 202612130059_uncollected_credit_notes_scope.sql
--
-- إصلاح نطاق الخصم في 058: الإشعارات الدائنة كانت بتتخصم من «غير محصل» حتى
-- لما الفواتير نفسها مفلترة بفلتر الإشعار مالوش علاقة بيه.
--
-- المثال اللي كشف الباج: الفلتر payment_status = 'paid'. الفواتير المدفوعة
-- مستحقها صفر، فالمجموع الخام = 0، والدالة كانت بتخصم 105 برضه، فترجع 0 مع
-- credit_notes_total = 105 — رقم بيقول «فيه 105 اتخصمت» من مستحق مش موجود
-- أصلًا. ونفس الحكاية مع البحث برقم فاتورة، ومع status = 'cancelled'.
--
-- القاعدة: الخصم بيمشي بس لما الاستعلام بيوصف نفس مجموعة الفواتير اللي
-- الإشعار الدائن بيعيش معاها:
--   • بلا فلتر حالة الدفع (p_payment_status) — الإشعار مش فاتورة مدفوعة/جزئية.
--   • بلا بحث برقم فاتورة (p_invoice_search) — الإشعار مش فاتورة بالرقم ده.
--   • بلا فلتر حالة غير المؤكد (p_status) — الإشعار بيتولد من بيع مؤكد.
-- أي فلتر من التلاتة موجود → الخصم بيتوقف: credit_notes_total = 0،
-- وcredit_notes_applied = false عشان الشاشة تعرف إن الرقم خام مش صافي.
--
-- فلتر الفرع والفترة والعميل بيفضل شغال مع الإشعارات زي الفواتير: دول بيوصفوا
-- نفس النطاق للاتنين.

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
$function$;
