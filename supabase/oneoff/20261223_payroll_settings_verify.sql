-- 20261223_payroll_settings_verify.sql
--
-- فحص أرقام «قبل/بعد» لترحيل 202612230007_payroll_settings.sql.
-- القسم الأول يتشغّل **قبل** الترحيل، والتاني **بعده**. كلها قراءة بس.
--
-- الطريقة: شغّل القسم (أ) وسجّل الأرقام، نفّذ الترحيل، شغّل القسم (ب) وقارن.

-- ===========================================================================
-- (أ) قبل الترحيل — المفروض الأعمدة الجديدة تكون ٠ والدالة مش موجودة
-- ===========================================================================

select 'companies'                as item, count(*)::text as value from public.companies
union all
select 'employee_salaries',                count(*)::text from public.employee_salaries
union all
select 'companies.payroll_* columns',
       count(*)::text
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'companies'
   and column_name in ('payroll_day_basis', 'payroll_fixed_days',
                       'overtime_multiplier', 'absence_day_factor',
                       'unpaid_leave_factor')
union all
select 'employee_salaries payroll columns',
       count(*)::text
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'employee_salaries'
   and column_name in ('day_rate', 'overtime_hours', 'overtime_amount',
                       'absence_days', 'absence_deduction', 'paid_leave_days',
                       'unpaid_leave_days', 'unpaid_leave_deduction',
                       'late_minutes')
union all
select 'employee_payroll_inputs exists',
       count(*)::text
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname = 'employee_payroll_inputs'
order by item;

-- ===========================================================================
-- (ب) بعد الترحيل
-- ===========================================================================

-- ١) كل الشركات واخدة القيم الافتراضية (مفيش NULL ومفيش صف اتغيّر)
select
  count(*)                                                                  as companies,
  count(*) filter (where payroll_day_basis = 'fixed_30')                     as fixed_30,
  count(*) filter (where payroll_day_basis = 'month_days')                   as month_days,
  count(*) filter (where payroll_fixed_days = 30)                            as fixed_days_30,
  count(*) filter (where overtime_multiplier = 1.50)                         as overtime_1_5,
  count(*) filter (where absence_day_factor = 1.00)                          as absence_1,
  count(*) filter (where unpaid_leave_factor = 1.00)                         as unpaid_leave_1,
  count(*) filter (where payroll_day_basis is null
                      or payroll_fixed_days is null
                      or overtime_multiplier is null
                      or absence_day_factor is null
                      or unpaid_leave_factor is null)                        as any_null
from public.companies;

-- ٢) الرواتب القديمة: البنود الجديدة صفر، والصافي زي ما هو (مفيش صف اتغيّر)
select
  count(*)                                              as salaries,
  count(*) filter (where overtime_amount = 0)           as overtime_zero,
  count(*) filter (where absence_deduction = 0)         as absence_zero,
  count(*) filter (where unpaid_leave_deduction = 0)    as unpaid_leave_zero,
  count(*) filter (where late_minutes = 0)              as late_zero,
  coalesce(sum(net_amount), 0)                          as net_total
from public.employee_salaries;

-- ٣) الدالة موجودة وبترجّع صف لكل موظف (عيّنة: أول ٥ موظفين)
select e.company_id,
       e.full_name,
       i.days_in_month,
       i.day_basis,
       i.fixed_days,
       i.overtime_multiplier,
       i.absence_day_factor,
       i.unpaid_leave_factor,
       i.base_salary,
       i.present_days,
       i.absence_days,
       i.paid_leave_days,
       i.unpaid_leave_days,
       i.late_minutes
  from public.employees e
  cross join lateral public.employee_payroll_inputs(
         e.company_id, e.id, date_trunc('month', current_date)::date
       ) i
 order by e.created_at desc
 limit 5;
