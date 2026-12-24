-- ROLLBACK_202612240003_invoice_scan_calls.sql
--
-- تراجع منفصل عن ملف التغيير. تنفيذه بيمسح عدّاد الاستهلاك بالكامل،
-- وبعده الـEdge Function بتكمل من غير حد لكل مستخدم (الحد الأقصى لحجم
-- الصورة بيفضل شغال جوّه الدالة).

drop table if exists public.invoice_scan_calls;
