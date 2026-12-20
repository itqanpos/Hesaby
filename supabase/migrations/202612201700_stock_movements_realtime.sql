-- ============================================================================
-- Migration : 202612201700_stock_movements_realtime.sql
-- Purpose   : Let the POS quantity badge follow stock movements live.
--
--   الكارت في نقطة البيع بيقرا الكمية من `warehouse_balances` (view على دفتر
--   الحركات `stock_movements`). الـview مش بتاعة Realtime، فالإشارة لازم تيجي
--   من الجدول نفسه: أي حركة مخزون على الفرع = الحدث اللي بيخلّي الشاشة تقرا
--   الأرقام من جديد.
--
--   من غير السطر ده القناة بتتفتح وبتفضل ساكتة (مفيش أحداث)، والشارة بتتحدّث
--   بس بنبضة الدقيقة أو بـreload — يعني نفس الباج اللي طارق شافه لما الفاتورة
--   بتتعمل من تاب/جهاز تاني.
--
--   آمنة للتشغيل أكتر من مرة: بتتشيك على العضوية قبل الإضافة.
--   مفيش تغيير بيانات ومفيش تغيير schema — publication بس.
-- ============================================================================

begin;

do $$
begin
  if exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'stock_movements'
  ) then
    raise notice 'stock_movements already in supabase_realtime';
  else
    execute 'alter publication supabase_realtime add table public.stock_movements';
    raise notice 'stock_movements added to supabase_realtime';
  end if;
end
$$;

commit;

-- ============================================================================
-- End of migration
-- ============================================================================
