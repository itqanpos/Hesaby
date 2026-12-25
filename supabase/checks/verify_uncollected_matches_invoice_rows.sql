-- supabase/checks/verify_uncollected_matches_invoice_rows.sql
--
-- الحالة اللي كشفت الباج (2026-12-25، شركة «QA Load Test - delete me»):
-- الكارت كان بيقول «متبقي 0.00» وجنبه «متبقي 4 فواتير»، وجدول الفواتير فيه
-- 3 فواتير صافي مستحقها 64.00 (30 + 17 + 17).
--
-- السبب: الدالة كانت بتجمع (total − paid_amount) وتخصم **كل** إشعارات دائنة
-- الشركة/الفترة من الإجمالي، فإشعارات 450.00 لأصحابها أرصدة دائنة (ومش عليهم
-- الفواتير دي) مسحت الـ64.00. الميجريشن 202612250001 بيخلي الرقم = مجموع
-- صفوف الفواتير: مستحق كل فاتورة على حدة ناقص الإشعارات الدائنة على فواتيرها.
--
-- قراءة فقط. بيطلع صف واحد: رقم الدالة، مجموع الصفوف، الفرق، العدّادين، والحكم.
-- (بيتبدّل الـcompany_id لو الشركة اتغيرت.)

with cfg as (
  select 'da2a1f54-0b64-468f-85b2-9897b5507c73'::uuid as company_id
),
fn as (
  select public.sales_uncollected_total((select company_id from cfg)) as j
),
invoice_rows as (
  select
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
     and s.status = 'confirmed'
),
totals as (
  select coalesce(sum(due), 0) as total,
         count(*) filter (where due > 0) as invoices_with_due
    from invoice_rows
)
select
  (f.j ->> 'uncollected_total')::numeric        as "رقم الدالة",
  t.total                                        as "مجموع صفوف الفواتير",
  (f.j ->> 'uncollected_total')::numeric - t.total as "الفرق",
  (f.j ->> 'invoices_with_due')::bigint          as "فواتير الدالة",
  t.invoices_with_due                            as "فواتير الصفوف",
  (f.j ->> 'uncollected_gross')::numeric         as "المستحق قبل الإشعارات",
  (f.j ->> 'credit_notes_total')::numeric        as "إشعارات مطبقة",
  case
    when abs((f.j ->> 'uncollected_total')::numeric - t.total) < 0.01
     and (f.j ->> 'invoices_with_due')::bigint = t.invoices_with_due
      then 'PASS'
    else 'FAIL'
  end                                            as "الحكم"
from fn f
cross join totals t;
