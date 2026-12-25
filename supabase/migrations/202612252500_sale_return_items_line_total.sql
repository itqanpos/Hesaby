-- ============================================================================
-- 202612252500_sale_return_items_line_total.sql
--
-- **ملاحظة المحاسب (2026-12-25):** `sale_return_items.line_total` مابيتحسبش من
-- الكمية × السعر زي `sale_items`. أي بند مرتجع بيتكتب بـ`line_total` اللي
-- التطبيق بعته (صفر في بعض المسارات)، فإجمالي المرتجع وتكلفته في القيود
-- بيطلعوا غلط.
--
-- الحل: نفس تريجر `sale_items` بالحرف — دالة `compute_sale_item_line_total()`
-- موجودة ومجرّبة، بنربطها على `sale_return_items` بدل ما نكتب نسخة تانية.
--
-- **بيمس داتا موجودة:** البنود القديمة اللي `line_total` بتاعها مش
-- `quantity × unit_price` بتتصحّح. الاستعلامات في آخر الملف: «قبل» و«بعد».
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- ١) التريجر (نفس دالة sale_items — بتقرا quantity وunit_price وتكتب line_total)
-- ----------------------------------------------------------------------------
drop trigger if exists trg_sale_return_items_compute_line_total
  on public.sale_return_items;

create trigger trg_sale_return_items_compute_line_total
  before insert or update of quantity, unit_price on public.sale_return_items
  for each row execute function public.compute_sale_item_line_total();

-- ----------------------------------------------------------------------------
-- ٢) تصحيح البنود القديمة + رأس المرتجع
-- ----------------------------------------------------------------------------
-- المشكلة مش في البنود بس: رأس المرتجع نفسه أصفار. المرتجعين المؤكدين
-- ee413d94 و7f591af5 عندهم `subtotal` و`total` = 0.00 بينما مجموع بنودهم
-- الصح 18 و95. تصحيح البنود لوحده بيسيب الرأس صفر والقيود غلط.
--
-- الحراس التلاتة بيتوقفوا لحظة التصحيح بس، جوّه نفس الترانزاكشن، وبيرجعوا
-- زي ما كانوا. **مفيش علامة تجاوز في أي حارس** — الحراس صح ومش بنضعّفهم
-- عشان ميجريشن لمرة واحدة.
--
-- «قبل»:
--   select r.id, r.subtotal, r.total,
--          coalesce(sum(i.line_total),0) as items_total
--     from public.sale_returns r
--     left join public.sale_return_items i on i.return_id = r.id
--    where r.status = 'confirmed'
--    group by r.id, r.subtotal, r.total
--   having abs(coalesce(r.subtotal,0) - coalesce(sum(i.line_total),0)) > 0.004
--       or abs(coalesce(r.total,0) - coalesce(sum(i.line_total),0)) > 0.004;
--   -- وللبنود:
--   select count(*) from public.sale_return_items
--    where line_total is distinct from round(quantity * unit_price, 4);

alter table public.sale_return_items
  disable trigger trg_sale_return_items_guard_mutation;
alter table public.sale_returns
  disable trigger trg_sale_returns_apply_status_change;

update public.sale_return_items
   set line_total = round(quantity * unit_price, 4)
 where line_total is distinct from round(quantity * unit_price, 4);

-- الرأس بيتحسب من البنود عن طريق `recompute_sale_return_totals` (تريجر AFTER
-- على البنود). البنود اللي اتغيّرت فوق شغّلته؛ اللي فاضل هو أي مرتجع رأسه
-- لسه مش مطابق لمجموع بنوده — بنلمس بند واحد فيه عشان التريجر يشتغل عليه.
update public.sale_return_items i
   set line_total = i.line_total
 where i.id in (
   select distinct on (ri.return_id) ri.id
     from public.sale_return_items ri
     join public.sale_returns r on r.id = ri.return_id
    where abs(coalesce(r.subtotal, 0)
              - coalesce((select sum(x.line_total) from public.sale_return_items x
                           where x.return_id = r.id), 0)) > 0.004
       or abs(coalesce(r.total, 0)
              - coalesce((select sum(x.line_total) from public.sale_return_items x
                           where x.return_id = r.id), 0)) > 0.004
 );

alter table public.sale_returns
  enable trigger trg_sale_returns_apply_status_change;
alter table public.sale_return_items
  enable trigger trg_sale_return_items_guard_mutation;

-- «بعد»: بنود مطابقة **ورأس مطابق**.
do $do$
declare
  v_items int;
  v_heads int;
begin
  select count(*) into v_items
    from public.sale_return_items
   where line_total is distinct from round(quantity * unit_price, 4);

  if v_items > 0 then
    raise exception 'LINE_TOTAL_BACKFILL_INCOMPLETE: % item rows still do not match quantity * unit_price', v_items;
  end if;

  select count(*) into v_heads
    from public.sale_returns r
   where abs(coalesce(r.subtotal, 0)
             - coalesce((select sum(i.line_total) from public.sale_return_items i
                          where i.return_id = r.id), 0)) > 0.004
      or abs(coalesce(r.total, 0)
             - coalesce((select sum(i.line_total) from public.sale_return_items i
                          where i.return_id = r.id), 0)) > 0.004;

  if v_heads > 0 then
    raise exception 'RETURN_HEADER_BACKFILL_INCOMPLETE: % sale_returns rows still do not match their items total', v_heads;
  end if;
end;
$do$;

commit;
