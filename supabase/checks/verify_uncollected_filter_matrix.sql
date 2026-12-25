-- supabase/checks/verify_uncollected_filter_matrix.sql
--
-- مصفوفة الاستدعاءات بعد 202612250001: لكل سيناريو فلترة، رقم الدالة جنب
-- الرقم المتوقع من صفوف الفواتير بنفس الفلاتر. الاتنين لازم يتساووا.
--
-- «المتوقع» = Σ max(total − paid − مرتجعات الفاتورة، 0) على الفواتير اللي
-- الفلاتر بتختارها — نفس معادلة عمود «صافي المستحق» في جدول الفواتير.
--
-- قراءة فقط.

with cfg as (
  select 'da2a1f54-0b64-468f-85b2-9897b5507c73'::uuid as company_id
),
invoice_due as (
  select
    s.invoice_number,
    s.status,
    s.payment_status,
    greatest(
      s.total
      - greatest(s.paid_amount, coalesce(pay.amount, 0))
      - coalesce(cr.amount, 0),
      0
    ) as due
    from public.sales s
    left join (
      select p.sale_id, sum(p.amount) as amount
        from public.sale_payments p
       where p.company_id = (select company_id from cfg)
       group by p.sale_id
    ) pay on pay.sale_id = s.id
    left join (
      select r.sale_id, sum(r.credit_amount) as amount
        from public.sale_returns r
       where r.company_id = (select company_id from cfg)
         and r.status = 'confirmed'
       group by r.sale_id
    ) cr on cr.sale_id = s.id
   where s.company_id = (select company_id from cfg)
),
scenarios (label, p_status, p_payment_status, p_search) as (
  values
    ('الكل (بلا فلاتر)',  null::text,  null::text,  null::text),
    ('مدفوعة فقط',        null,        'paid',      null),
    ('جزئية فقط',         null,        'partial',   null),
    ('غير مدفوعة فقط',    null,        'unpaid',    null),
    ('بحث برقم فاتورة',   null,        null,        'INV-2026-0523'),
    ('ملغاة فقط',         'cancelled', null,        null)
)
select
  sc.label                                                       as "السيناريو",
  coalesce((
    select sum(d.due)
      from invoice_due d
     where d.status = coalesce(sc.p_status, 'confirmed')
       and (sc.p_payment_status is null
            or d.payment_status = sc.p_payment_status)
       and (nullif(trim(coalesce(sc.p_search, '')), '') is null
            or d.invoice_number ilike '%' || trim(sc.p_search) || '%')
  ), 0)                                                          as "المتوقع من الصفوف",
  (public.sales_uncollected_total(
     (select company_id from cfg),
     null, sc.p_status, sc.p_payment_status,
     null, null, null, null, sc.p_search
   ) ->> 'uncollected_total')::numeric                           as "الدالة",
  (public.sales_uncollected_total(
     (select company_id from cfg),
     null, sc.p_status, sc.p_payment_status,
     null, null, null, null, sc.p_search
   ) ->> 'invoices_with_due')::bigint                            as "فواتير الدالة"
from scenarios sc
order by sc.label;
