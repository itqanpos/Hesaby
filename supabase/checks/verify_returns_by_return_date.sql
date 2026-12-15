-- ============================================================================
-- supabase/checks/verify_returns_by_return_date.sql
--
-- بيطبع أرقام «المرتجعات في الأرباح» لشهر واحد، بالطريقتين، عشان الفرق يبان
-- بالأرقام بدل الكلام:
--   (أ) المرتجعات بتاريخ المرتجع، وحدود الشهر بتوقيت الشركة  ← الصح
--   (ب) المرتجعات بتاريخ المرتجع، بس الحدود بتوقيت الجلسة (UTC) ← النسخة القديمة
--   (ج) المرتجعات محسوبة بتاريخ الفاتورة الأصلية ← الطريقة الغلط اللي بنتجنبها
--
-- الاستخدام:
--   psql "$URI" -v company="'<company uuid>'" -v from_date="'2026-12-01'" \
--        -v to_date="'2026-11-30'" -f supabase/checks/verify_returns_by_return_date.sql
--   (to_date هنا **آخر يوم في الشهر**، مش بداية الشهر اللي بعده)
-- ============================================================================

with p as (
  select :company::uuid as company_id,
         :from_date::date as from_date,
         :to_date::date   as to_date
),
tz as (
  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo') as tz
    from public.companies c, p
   where c.id = p.company_id
),
b as (
  select p.company_id,
         p.from_date,
         p.to_date,
         (p.from_date::timestamp at time zone tz.tz) as from_ts,
         ((p.to_date + 1)::timestamp at time zone tz.tz) as to_ts,
         -- النسخة القديمة: p_from بيوصل timestamptz بـUTC و`::date` بتاعه
         -- بيرجع يوم لورا في التوقيتات الموجبة زي القاهرة.
         ((p.from_date::timestamp at time zone tz.tz) at time zone 'UTC')::date as old_from_date,
         (((p.to_date + 1)::timestamp at time zone tz.tz) at time zone 'UTC')::date as old_to_date
    from p, tz
)
select
  -- (أ) الصح: مرتجعات الشهر بتاريخ المرتجع وحدود الشركة
  (select coalesce(sum(r.total), 0)
     from public.sale_returns r, b
    where r.company_id = b.company_id and r.status = 'confirmed'
      and r.return_date >= b.from_date and r.return_date <= b.to_date) as returns_by_return_date,
  -- (ب) نفس الطريقة بحدود UTC (النسخة اللي على البرودكشن قبل الإصلاح)
  (select coalesce(sum(r.total), 0)
     from public.sale_returns r, b
    where r.company_id = b.company_id and r.status = 'confirmed'
      and r.return_date >= b.old_from_date and r.return_date < b.old_to_date) as returns_old_utc_bounds,
  -- (ج) الطريقة الغلط: المرتجع بيتحسب في شهر الفاتورة الأصلية
  (select coalesce(sum(r.total), 0)
     from public.sale_returns r
     join public.sales s on s.id = r.sale_id
     , b
    where r.company_id = b.company_id and r.status = 'confirmed'
      and s.sale_date >= b.from_ts and s.sale_date < b.to_ts) as returns_by_invoice_date,
  -- الفرق بين الصح والطريقة الغلط = مرتجعات على فواتير من شهور تانية
  (select coalesce(sum(r.total), 0)
     from public.sale_returns r
     left join public.sales s on s.id = r.sale_id
     , b
    where r.company_id = b.company_id and r.status = 'confirmed'
      and r.return_date >= b.from_date and r.return_date <= b.to_date
      and (s.id is null or s.sale_date < b.from_ts or s.sale_date >= b.to_ts)) as returns_moved_from_invoice_month;
