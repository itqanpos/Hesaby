-- ============================================================================
-- Checks for 202612150130_offline_sale_paid_after_items.sql — read-only.
-- شغّل كل استعلام لوحده في SQL Editor.
-- ============================================================================

-- 1) الدالة بقت بتكتب المسودة بمدفوع صفر وبتحدّث paid_amount بعد البنود.
select
  position('v_subtotal, v_discount, v_tax, v_total, 0,' in pg_get_functiondef(p.oid)) > 0
    as draft_written_with_zero_paid,
  position('set paid_amount = v_paid' in pg_get_functiondef(p.oid)) > 0
    as paid_set_after_items,
  position('v_product_id, v_unit_id, v_qty' in pg_get_functiondef(p.oid)) > 0
    as lines_use_own_product
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname = 'create_offline_sale'
  and pg_get_function_identity_arguments(p.oid) = 'p_company_id uuid, p_client_uuid uuid, p_payload jsonb';

-- 2) بعد ما المندوب يعمل بيعة بأكتر من صنف: الفاتورة بتتأكد ومدفوعها = إجماليها.
select s.invoice_number, s.status, s.total, s.paid_amount,
       count(si.id) as items,
       count(distinct si.product_id) as distinct_products
  from public.sales s
  join public.sale_items si on si.sale_id = s.id
 where s.company_id = 'b81c68cb-a9e2-491f-85de-2c1ee9319758'   -- شركة محمد
   and s.sales_rep_id is not null
   and s.created_at > now() - interval '1 day'
 group by 1, 2, 3, 4
 order by 1 desc
 limit 10;

-- 3) أي فاتورة متعددة الأصناف بعد الإصلاح لازم كل بند فيها يكون بصنفه
--    (مش كلهم بآخر صنف). لو distinct_products < items في فاتورة معمولة من
--    التطبيق يبقى لسه فيه مشكلة.
