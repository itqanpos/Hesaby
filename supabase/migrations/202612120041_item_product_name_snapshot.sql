-- ============================================================================
-- 202612120041_item_product_name_snapshot.sql
--
-- المشكلة: إيصال المرتجع (وغيره) بياخد اسم الصنف من `products` وقت العرض.
-- لو المنتج اتحذف أو اتحذف اسمه، الإيصال بيطبع «منتج محذوف» — نص داخلي —
-- في إيد العميل. نفس الشيء بيأثر على فواتير قديمة وتقارير أرباح.
--
-- الحل: اسم الصنف يتخزن snapshot وقت الحركة على:
--   * sale_items
--   * sale_return_items
--   * purchase_items
-- ويتقرأ من العمود في الإيصالات والتقارير، ومنتجات لاحقة تتغير أو تتحذف
-- مش بتأثر على مستند اتعمل خلاص.
--
-- الـbackfill بيملا الصفوف القديمة من `products` (لو المنتج لسه موجود)،
-- والصفوف اللي منتجها اتحذف فعلاً بتفضل NULL — والكود بيعرض `product_id`
-- المختصر بدل «منتج محذوف» عشان مايبقاش فيه نص داخلي في إيد العميل.
--
-- مفيش أي تعديل على منطق أو أرصدة. أعمدة نصية بس.
-- ============================================================================

begin;

alter table public.sale_items
  add column if not exists product_name text;

alter table public.sale_return_items
  add column if not exists product_name text;

alter table public.purchase_items
  add column if not exists product_name text;

comment on column public.sale_items.product_name is
  'Product name as it was when the line was created. Receipts and reports read '
  'this, so renaming or deleting the product never changes a past document.';

comment on column public.sale_return_items.product_name is
  'Product name snapshot for the return receipt.';

comment on column public.purchase_items.product_name is
  'Product name snapshot for the purchase invoice.';

-- backfill: بس للصفوف اللي لسه فاضية ومنتجها موجود.
update public.sale_items si
   set product_name = p.name
  from public.products p
 where p.id = si.product_id
   and si.product_name is null;

update public.sale_return_items sri
   set product_name = p.name
  from public.products p
 where p.id = sri.product_id
   and sri.product_name is null;

update public.purchase_items pi
   set product_name = p.name
  from public.products p
 where p.id = pi.product_id
   and pi.product_name is null;

commit;

-- تحقق بعد التنفيذ:
-- select count(*) filter (where product_name is null) as missing, count(*) as total
--   from public.sale_items;
