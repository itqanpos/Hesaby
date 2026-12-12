-- ============================================================================
-- 202612120042_fill_item_product_name.sql
--
-- بعد ما اتضاف عمود `product_name` على `sale_items` و`sale_return_items`
-- و`purchase_items` (ميجريشن 041)، لازم أي صف جديد يتكتب فيه الاسم وقت
-- الإدخال — من التطبيق، من تطبيق المندوب، أو من طابور الأوفلاين.
--
-- الحل: تريجر BEFORE INSERT على الجداول التلاتة بيملّي الاسم من `products`
-- لو الصف جاي من غير اسم. الكود بعد كده بيقرا العمود بس.
--
-- الشروط المتعمدة:
--  * BEFORE INSERT فقط — مفيش أي UPDATE على صفوف موجودة، فحواجز تعديل
--    بنود الفواتير (`guard_*_items_mutation`) مش بتتلمس.
--  * بيملّي بس لو `product_name` فاضي (NULL أو نص فاضي) — الاسم اللي جاي من
--    التطبيق بيفضل زي ما هو.
--  * لو المنتج مش موجود (اتحذف) بيسيب NULL ومايرميش خطأ — الكود بيعرض كود
--    الصنف في الحالة دي.
--  * `security definer` عشان يقرأ `products` بغض النظر عن RLS المستخدم.
-- ============================================================================

create or replace function public.fill_item_product_name()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_name text;
begin
  if nullif(btrim(coalesce(new.product_name, '')), '') is not null then
    return new;
  end if;

  if new.product_id is null then
    return new;
  end if;

  select p.name into v_name
    from public.products p
   where p.id = new.product_id;

  if v_name is not null then
    new.product_name := v_name;
  end if;

  return new;
end;
$function$;

comment on function public.fill_item_product_name() is
  'BEFORE INSERT on item tables: fills product_name from products when the row '
  'arrives without one, so every document keeps the name it was made with. '
  'Leaves it NULL when the product no longer exists.';

drop trigger if exists trg_sale_items_fill_product_name on public.sale_items;
create trigger trg_sale_items_fill_product_name
before insert on public.sale_items
for each row
execute function public.fill_item_product_name();

drop trigger if exists trg_sale_return_items_fill_product_name on public.sale_return_items;
create trigger trg_sale_return_items_fill_product_name
before insert on public.sale_return_items
for each row
execute function public.fill_item_product_name();

drop trigger if exists trg_purchase_items_fill_product_name on public.purchase_items;
create trigger trg_purchase_items_fill_product_name
before insert on public.purchase_items
for each row
execute function public.fill_item_product_name();

-- تحقق بعد التنفيذ (الصفوف الجديدة بعد التنفيذ لازم تكون مليانة):
-- select count(*) filter (where product_name is null) as missing, count(*) as total
--   from public.sale_items where created_at > now() - interval '1 hour';
