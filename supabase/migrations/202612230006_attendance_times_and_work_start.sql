-- 202612230006_attendance_times_and_work_start.sql
--
-- احتياجات شاشة الحضور وحساب الراتب (قرار محمد 2026-12-23):
--
--   ١) `company_settings.work_start_time` — ساعة بداية العمل، منها بيتحسب
--      التأخير. التأخير **تقرير بس** ومابيتخصمش من الراتب (قرار محمد).
--   ٢) `attendance_records.leave_paid` — الإجازة نوعين: مدفوعة أو غير مدفوعة.
--      الافتراضي «مدفوعة» عشان مايتخصمش من حد بالغلط.
--
-- أوقات الحضور والانصراف موجودة أصلًا (`check_in_time` / `check_out_time`)
-- وكانت الشاشة مش بتملأها — الكود بقى بيملأها.
--
-- آمن يتنفذ أكتر من مرة. مفيش تغيير على أي صف موجود.

begin;

alter table public.company_settings
  add column if not exists work_start_time time not null default '09:00';

comment on column public.company_settings.work_start_time is
  'ساعة بداية العمل. منها بيتحسب التأخير (تقرير فقط، مفيش خصم).';

alter table public.attendance_records
  add column if not exists leave_paid boolean not null default true;

comment on column public.attendance_records.leave_paid is
  'إجازة مدفوعة (true) أو غير مدفوعة (false). بتفرق في حساب الراتب.';

commit;
