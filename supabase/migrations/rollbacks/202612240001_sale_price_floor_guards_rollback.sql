-- rollback لـ 202612240001_sale_price_floor_guards.sql
--
-- بيرجّع القاعدة للحالة اللي كانت عليها قبل الملف: مفيش دوال حراسة ولا
-- تريجرز. (ده بيرجّع **الثقب** كمان — استخدمه بس لو الملف اتنفّذ بالغلط
-- على قاعدة مفيهاش الحراس أصلاً.)
begin;

drop trigger if exists sale_items_price_guard on public.sale_items;
drop trigger if exists sales_price_guard on public.sales;

drop function if exists public.enforce_sale_item_price_guard();
drop function if exists public.enforce_sale_pricing_guard();
drop function if exists public.assert_sale_item_price_floor(uuid, uuid, uuid, numeric, uuid);
drop function if exists public.assert_sale_pricing(uuid);

commit;
