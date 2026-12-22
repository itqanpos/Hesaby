-- ============================================================================
-- Migration : 202612220900_unique_product_name.sql
-- Purpose   : قاعدة محمد (2026-12-21): **ممنوع صنفين بنفس الاسم في نفس الشركة**.
--
-- التطبيق بيمنع التكرار من زمان (product_name_guard.dart + ProductsNotifier)،
-- بس ده حارس على العميل: أي كتابة من الويب، أو إدخال مباشر، أو جهازين في نفس
-- اللحظة بيعدّوا من فوقه. الفهرس ده هو الحارس الأخير على مستوى القاعدة.
--
-- التوحيد لازم يطابق توحيد التطبيق بالحرف:
--   trim + المسافات المتعددة = مسافة واحدة + حروف صغيرة
--   (normalizeProductName في product_name_guard.dart).
--
-- القياس قبل الكتابة (شغّله الليدر على الإنتاج، 2026-12-22):
--   0 مجموعات مكررة في كل الشركات · 0 أصناف متورطة · 1624 صنف على 6 شركات.
--   يعني الفهرس مش بيوقف أي مستخدم حالي ومفيش داتا محتاجة دمج.
--
-- ملاحظة: مش `concurrently` — الميجريشن بيتطبّق جوه transaction، و1624 صف
-- بتتعمل في لحظة. الحراس تحت بيفشلوا الميجريشن لو ظهر تكرار بين القياس
-- والتطبيق.
-- ============================================================================

begin;

-- حارس 1: مفيش تكرار لحظة التطبيق. لو ظهر، الميجريشن بتفشل برسالة واضحة
-- بدل ما تفشل برسالة فهرس مبهمة.
do $$
declare
  v_groups integer;
begin
  select count(*) into v_groups
  from (
    select p.company_id,
           lower(regexp_replace(btrim(p.name), '\s+', ' ', 'g')) as norm_name
    from public.products p
    group by 1, 2
    having count(*) > 1
  ) d;

  if v_groups > 0 then
    raise exception
      'فيه % مجموعة أسماء مكررة — الفهرس مش هيتعمل. شغّل استعلام التكرارات وقرّر الدمج الأول.',
      v_groups;
  end if;
end $$;

-- حارس 2: مفيش أسماء فاضية بعد التوحيد (اسم فاضي مش تكرار، بس بيكسر الفكرة).
do $$
declare
  v_empty integer;
begin
  select count(*) into v_empty
  from public.products p
  where btrim(p.name) = '';

  if v_empty > 0 then
    raise notice 'تحذير: % صنف اسمه فاضي — الفهرس هيتعمل، بس راجعهم.', v_empty;
  end if;
end $$;

create unique index if not exists uniq_products_company_name_norm
  on public.products (
    company_id,
    lower(regexp_replace(btrim(name), '\s+', ' ', 'g'))
  );

comment on index public.uniq_products_company_name_norm is
  'ممنوع صنفين بنفس الاسم في نفس الشركة (توحيد: trim + مسافات + حروف صغيرة). قاعدة محمد 2026-12-21.';

commit;

-- ----------------------------------------------------------------------------
-- التحقق بعد التطبيق (شغّله واقرأ النتيجة):
--   select indexname, indexdef from pg_indexes
--   where tablename = 'products' and indexname = 'uniq_products_company_name_norm';
--   -- المتوقع: صف واحد، وفيه lower(regexp_replace(btrim((name)::text ...
--
--   -- محاولة إدخال مكرر لازم ترفض بـ23505:
--   -- insert into public.products (company_id, name, ...) values (...);
--
-- التراجع:
--   drop index if exists public.uniq_products_company_name_norm;
-- ----------------------------------------------------------------------------
