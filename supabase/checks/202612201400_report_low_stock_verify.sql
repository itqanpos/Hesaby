-- ============================================================================
-- 202612201400_report_low_stock_verify.sql
--
-- قراءة فقط. شغّلها قبل الميجريشن وبعده على شركة الاختبار (QA TEST 922) وعلى
-- شركة محمد، وقارن الأرقام. مفيش أي كتابة.
--
--   select count(*) from public.report_low_stock('<company_id>'::uuid, null);
--
-- والتفصيل اللي يوضّح الفرق: كام صنف رصيده صفر وفيه حركة، وكام صنف عمره ما
-- اتحرك أصلًا.
-- ============================================================================

-- 1) إجمالي صفوف التقرير
select count(*) as report_rows
  from public.report_low_stock(:'company_id'::uuid, null);

-- 2) الأصناف اللي رصيدها صفر وعندها حركة مخزون (المفروض يظهروا)
select count(*) as zero_with_movements
  from public.products p
 where p.company_id = :'company_id'::uuid
   and coalesce(p.is_active, true)
   and exists (
     select 1 from public.stock_movements m
      where m.company_id = p.company_id and m.product_id = p.id
   )
   and not exists (
     select 1 from public.inventory_balances ib
      where ib.company_id = p.company_id
        and ib.product_id = p.id
        and ib.quantity_on_hand > 0
   );

-- 3) الأصناف اللي رصيدها صفر وعمرها ما اتحركت (المفروض ما يظهروش)
select count(*) as zero_never_moved
  from public.products p
 where p.company_id = :'company_id'::uuid
   and coalesce(p.is_active, true)
   and not exists (
     select 1 from public.stock_movements m
      where m.company_id = p.company_id and m.product_id = p.id
   )
   and not exists (
     select 1 from public.inventory_balances ib
      where ib.company_id = p.company_id
        and ib.product_id = p.id
        and ib.quantity_on_hand > 0
   );
