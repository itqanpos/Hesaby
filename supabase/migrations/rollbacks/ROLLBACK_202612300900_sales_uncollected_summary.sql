-- ROLLBACK_202612300900_sales_uncollected_summary.sql
--
-- بترجّع القاعدة زي ما كانت: الدالة دي مضافة بس، ومفيش أي حاجة تانية
-- اتغيّرت. التطبيق الحالي مش بينادي عليها أصلًا.

drop function if exists public.sales_uncollected_summary(uuid, uuid, timestamptz, timestamptz);
