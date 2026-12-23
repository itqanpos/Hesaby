-- 20261223_payroll_settings_rollback.sql
--
-- رجوع ترحيل 202612230007_payroll_settings.sql. ملف منفصل، بيتشغّل لوحده
-- وبس لو الترحيل عمل مشكلة.
--
-- ⚠️ تحذير مهم قبل التشغيل:
--   • رجوع الأعمدة بيمسح أي بنود راتب اتسجلت بعد الترحيل (الإضافي، الغياب،
--     الإجازات، أجر اليوم). لو فيه رواتب اتحفظت بالبنود الجديدة، خد نسخة
--     احتياطية من `employee_salaries` الأول.
--   • إعدادات الشركة (٥ أعمدة) بترجع للافتراضي، وأي شركة غيّرت قيمها
--     هترجع ٣٠ / ١٫٥ / ١ / ١.
--   • التطبيق لازم يرجع للنسخة اللي قبل الباتش في نفس الوقت، وإلا هيقرا
--     أعمدة مش موجودة.
--
-- الترتيب: وقّف الكود الجديد → شغّل الملف ده → رجّع النسخة القديمة.

begin;

-- ١) الدالة
drop function if exists public.employee_payroll_inputs(uuid, uuid, date);

-- ٢) بنود الراتب
alter table public.employee_salaries
  drop constraint if exists employee_salaries_hours_check,
  drop constraint if exists employee_salaries_days_check;

alter table public.employee_salaries
  drop column if exists day_rate,
  drop column if exists overtime_hours,
  drop column if exists overtime_amount,
  drop column if exists absence_days,
  drop column if exists absence_deduction,
  drop column if exists paid_leave_days,
  drop column if exists unpaid_leave_days,
  drop column if exists unpaid_leave_deduction,
  drop column if exists late_minutes;

-- ٣) إعدادات الشركة
alter table public.companies
  drop constraint if exists companies_payroll_day_basis_check,
  drop constraint if exists companies_payroll_fixed_days_check,
  drop constraint if exists companies_overtime_multiplier_check,
  drop constraint if exists companies_absence_day_factor_check,
  drop constraint if exists companies_unpaid_leave_factor_check;

alter table public.companies
  drop column if exists payroll_day_basis,
  drop column if exists payroll_fixed_days,
  drop column if exists overtime_multiplier,
  drop column if exists absence_day_factor,
  drop column if exists unpaid_leave_factor;

commit;
