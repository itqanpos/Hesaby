-- verify_rep_sale_attribution.sql
--
-- تحقق يدوي بعد 065، على شركة الاختبار، بمندوب عنده عهدة:
--   1. قبل البيعة: خُد رصيد مخزن الفرع ورصيد عهدة المندوب لصنف واحد.
--   2. اعمل بيعة من تطبيق المندوب لنفس الصنف.
--   3. شغّل الاستعلامات تحت: المفروض عهدة المندوب تنقص، ومخزن الفرع ما يتغيّرش،
--      والفاتورة تطلع بـsales_rep_id بتاع المندوب.
--
-- مش جزء من الميجريشن: بيع تجريبي بيكتب بيانات، فبيتعمل بقرار من صاحب الشركة
-- مش من ملف هجرة.

-- (أ) آخر فاتورة من المندوب: هل اتربطت بيه؟
select s.id,
       s.invoice_number,
       s.created_at,
       s.sales_rep_id,
       sr.name as rep_name,
       sr.warehouse_id as rep_warehouse
from public.sales s
left join public.sales_reps sr on sr.id = s.sales_rep_id
order by s.created_at desc
limit 5;

-- (ب) حركات المخزون بتاعة آخر 5 فواتير: أي مخزن اتخصم؟
select sm.created_at,
       sm.reference_type,
       sm.reference_id,
       sm.warehouse_id,
       w.name as warehouse_name,
       sm.product_id,
       sm.quantity
from public.stock_movements sm
left join public.warehouses w on w.id = sm.warehouse_id
order by sm.created_at desc
limit 20;

-- (ج) مقارنة الرصيدين لنفس الصنف (بدّل المعرّفات بمعرّفات الشركة والمندوب
-- والصنف اللي بتجرّب عليه).
-- select
--   (select quantity_on_hand from public.warehouse_balances
--     where warehouse_id = '<مخزن المندوب>' and product_id = '<الصنف>') as custody_qty,
--   (select quantity_on_hand from public.warehouse_balances
--     where warehouse_id = '<مخزن الفرع>' and product_id = '<الصنف>') as branch_qty;
