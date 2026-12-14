-- 202612140084_rep_stock_request_barcode.sql
--
-- شاشة «طلب توريد بضاعة» في تطبيق المندوب بتقول «ابحث بالاسم أو امسح
-- الباركود»، والبحث كان بيمطابق الاسم والـSKU بس: الباركود مش موجود أصلًا
-- في `WarehouseStockItem`، فمسح باركود مكانش بيلاقي حاجة.
--
-- التغيير: `get_main_warehouse_stock_for_rep` بترجّع `barcode` كمان.
--
-- ملاحظة: زيادة عمود في `RETURNS TABLE` بتغيّر نوع الإرجاع، و`create or
-- replace` بيرفض ده — فالدالة بتتشال وتتعاد. العميل بيناديها بالاسم وبيقرا
-- الأعمدة بالاسم، فالعمود الزيادة مش بيكسر أي نسخة قديمة من التطبيق.
--
-- آمنة للتشغيل أكثر من مرة.

begin;

drop function if exists public.get_main_warehouse_stock_for_rep(uuid);

CREATE OR REPLACE FUNCTION public.get_main_warehouse_stock_for_rep(p_company_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, barcode text, unit_id uuid, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_main_wh uuid; v_branch_id uuid;
begin
  if not exists (
    select 1 from sales_reps
    where user_id = auth.uid() and company_id = p_company_id and is_active = true
  ) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  -- `limit 1` من غير ترتيب كان بياخد مخزن عشوائي لما الشركة عندها أكتر من
  -- مخزن رئيسي. الأقدم هو المقصود.
  select id, branch_id into v_main_wh, v_branch_id
  from warehouses
  where company_id = p_company_id and kind = 'main'
  order by created_at, id
  limit 1;
  if v_main_wh is null then return; end if;

  return query
    select p.id, p.name, p.sku, nullif(btrim(coalesce(p.barcode, '')), ''),
           p.default_unit_id, u.name, ib.quantity_on_hand
    from inventory_balances ib
    join products p on p.id = ib.product_id and p.company_id = p_company_id
    left join units u on u.id = p.default_unit_id
    where ib.branch_id = v_branch_id
      and ib.company_id = p_company_id
      and ib.quantity_on_hand > 0
    order by p.name;
end $function$;

comment on function public.get_main_warehouse_stock_for_rep(uuid) is
  'Stock of the company main warehouse as a rep sees it when asking for goods, including the product barcode so a scanned barcode can find the row.';

revoke all on function public.get_main_warehouse_stock_for_rep(uuid) from public;
revoke all on function public.get_main_warehouse_stock_for_rep(uuid) from anon;
grant execute on function public.get_main_warehouse_stock_for_rep(uuid) to authenticated;

commit;
