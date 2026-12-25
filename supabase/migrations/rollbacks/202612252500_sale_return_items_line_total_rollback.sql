-- ============================================================================
-- rollback: 202612252500_sale_return_items_line_total.sql
--
-- بيرجّع الحالة اللي كانت: مفيش تريجر على `sale_return_items`.
-- **تنبيه:** تصحيح `line_total` في البنود القديمة **مش بيرجع** — القيم القديمة
-- كانت غلط، ومفيش نسخة احتياطية منها في الملف ده. لو محتاجينها، تتاخد قبل
-- التنفيذ:
--   create table public.sale_return_items_line_total_backup_20261225 as
--   select id, line_total from public.sale_return_items;
-- ============================================================================

begin;

drop trigger if exists trg_sale_return_items_compute_line_total
  on public.sale_return_items;

commit;
