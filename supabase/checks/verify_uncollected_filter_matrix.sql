-- supabase/checks/verify_uncollected_filter_matrix.sql
--
-- مصفوفة الاستدعاءات: نفس الشركة، سيناريو في كل صف، والرقم قبل 059 وبعدها.
-- «قبل» = 058: بتخصم كل الإشعارات الدائنة في نطاق الشركة/الفرع/الفترة/العميل
-- مهما كانت فلاتر الفواتير. «بعد» = 059: بتخصم بس لما الفلاتر بتوصف نفس
-- مجموعة الفواتير.
--
-- قراءة فقط. بيتنفّذ بعد 059.

with cfg as (
  select 'c1e86976-6aa6-4878-bc82-5dbae0633848'::uuid as company_id
),
scenarios (label, p_status, p_payment_status, p_search) as (
  values
    ('الكل (بلا فلاتر)',        null::text,  null::text,  null::text),
    ('مدفوعة فقط',              null,        'paid',      null),
    ('جزئية فقط',               null,        'partial',   null),
    ('غير مدفوعة فقط',          null,        'unpaid',    null),
    ('بحث برقم فاتورة',         null,        null,        'INV'),
    ('ملغاة فقط',               'cancelled', null,        null)
),
gross as (
  select sc.*,
         coalesce((
           select sum(greatest(s.total - s.paid_amount, 0))
             from public.sales s
            where s.company_id = (select company_id from cfg)
              and s.status = coalesce(sc.p_status, 'confirmed')
              and (sc.p_payment_status is null
                   or s.payment_status = sc.p_payment_status)
              and (nullif(trim(coalesce(sc.p_search, '')), '') is null
                   or s.invoice_number ilike '%' || trim(sc.p_search) || '%')
         ), 0) as gross_total
    from scenarios sc
),
credits_in_scope as (
  select coalesce(sum(r.total), 0) as amount
    from public.sale_returns r
   where r.company_id = (select company_id from cfg)
     and r.status = 'confirmed'
     and r.refund_method = 'credit_note'
     and r.total > 0
)
select
  g.label                                                        as "السيناريو",
  g.gross_total                                                  as "الخام",
  (select amount from credits_in_scope)                          as "إشعارات النطاق",
  greatest(g.gross_total - (select amount from credits_in_scope), 0) as "قبل 058",
  (public.sales_uncollected_total(
     (select company_id from cfg),
     null, g.p_status, g.p_payment_status,
     null, null, null, null, g.p_search
   ) ->> 'uncollected_total')::numeric                           as "بعد 059",
  (public.sales_uncollected_total(
     (select company_id from cfg),
     null, g.p_status, g.p_payment_status,
     null, null, null, null, g.p_search
   ) ->> 'credit_notes_total')::numeric                          as "إشعارات مخصومة (059)",
  (public.sales_uncollected_total(
     (select company_id from cfg),
     null, g.p_status, g.p_payment_status,
     null, null, null, null, g.p_search
   ) ->> 'credit_notes_applied')::boolean                        as "الخصم شغال؟"
from gross g
order by g.label;
