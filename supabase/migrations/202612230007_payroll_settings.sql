-- 202612230007_payroll_settings.sql
--
-- حساب الراتب (قرار محمد 2026-12-23): «كل مكان بيحسب بطريقة معينة، إذا الشركة
-- تحدد يوم الغياب والإضافي» — يعني مفيش أرقام ثابتة في الكود، كل معامل بيتحدد
-- من إعدادات الشركة:
--
--   ١) `companies.payroll_day_basis`   — أجر اليوم = الأساس ÷ ٣٠ (fixed_30)
--      أو الأساس ÷ عدد أيام الشهر (month_days).
--   ٢) `companies.payroll_fixed_days`  — عدد الأيام في وضع fixed_30 (٣٠ افتراضي).
--   ٣) `companies.overtime_multiplier` — معامل الساعة الإضافية (١.٥ افتراضي).
--   ٤) `companies.absence_day_factor`  — قيمة خصم يوم الغياب كمعامل من أجر اليوم
--      (١ افتراضي = يوم كامل).
--   ٥) `companies.unpaid_leave_factor` — خصم يوم الإجازة غير المدفوعة كمعامل من
--      أجر اليوم (١ افتراضي). منفصل عن الغياب لأن الشركة ممكن تسامح فيها.
--
-- وبنود الراتب الجديدة على `employee_salaries` عشان الكشف يفضل محفوظ كامل
-- حتى لو الإعدادات اتغيّرت بعد كده:
--
--   day_rate · overtime_hours · overtime_amount · absence_days ·
--   absence_deduction · paid_leave_days · unpaid_leave_days ·
--   unpaid_leave_deduction · late_minutes (تقرير بس، مفيش خصم عليه).
--
-- ودالة `employee_payroll_inputs` بترجّع مدخلات الحساب لموظف في شهر: أيام
-- الشهر، الإعدادات، وأيام الحضور/الغياب/الإجازات ودقايق التأخير من سجلات
-- الحضور. **الحساب المالي نفسه في مكان واحد في التطبيق** (`PayrollCalculator`)،
-- والدالة دي بترجّع المدخلات بس — مفيش فلوس محسوبة هنا عشان مايبقاش فيه
-- مصدرين للحساب.
--
-- آمن يتنفذ أكتر من مرة. مفيش تغيير على أي صف موجود (كل الأعمدة الجديدة
-- لها افتراضي).

begin;

-- ---------------------------------------------------------------------------
-- ١) إعدادات الشركة
-- ---------------------------------------------------------------------------

alter table public.companies
  add column if not exists payroll_day_basis text not null default 'fixed_30',
  add column if not exists payroll_fixed_days integer not null default 30,
  add column if not exists overtime_multiplier numeric(5,2) not null default 1.50,
  add column if not exists absence_day_factor numeric(5,2) not null default 1.00,
  add column if not exists unpaid_leave_factor numeric(5,2) not null default 1.00;

alter table public.companies
  drop constraint if exists companies_payroll_day_basis_check,
  drop constraint if exists companies_payroll_fixed_days_check,
  drop constraint if exists companies_overtime_multiplier_check,
  drop constraint if exists companies_absence_day_factor_check,
  drop constraint if exists companies_unpaid_leave_factor_check;

alter table public.companies
  add constraint companies_payroll_day_basis_check
    check (payroll_day_basis in ('fixed_30', 'month_days')),
  add constraint companies_payroll_fixed_days_check
    check (payroll_fixed_days between 1 and 31),
  add constraint companies_overtime_multiplier_check
    check (overtime_multiplier >= 0 and overtime_multiplier <= 10),
  add constraint companies_absence_day_factor_check
    check (absence_day_factor >= 0 and absence_day_factor <= 10),
  add constraint companies_unpaid_leave_factor_check
    check (unpaid_leave_factor >= 0 and unpaid_leave_factor <= 10);

comment on column public.companies.payroll_day_basis is
  'أساس أجر اليوم: fixed_30 = الأساس ÷ payroll_fixed_days، month_days = الأساس ÷ أيام الشهر.';
comment on column public.companies.payroll_fixed_days is
  'عدد أيام الأساس لما payroll_day_basis = fixed_30 (٣٠ افتراضي).';
comment on column public.companies.overtime_multiplier is
  'معامل ساعة الإضافي من أجر الساعة (١.٥ افتراضي).';
comment on column public.companies.absence_day_factor is
  'خصم يوم الغياب كمعامل من أجر اليوم (١ = يوم كامل).';
comment on column public.companies.unpaid_leave_factor is
  'خصم يوم الإجازة غير المدفوعة كمعامل من أجر اليوم (١ = يوم كامل).';

-- ---------------------------------------------------------------------------
-- ٢) بنود الراتب المحفوظة
-- ---------------------------------------------------------------------------

alter table public.employee_salaries
  add column if not exists day_rate numeric(14,2) not null default 0,
  add column if not exists overtime_hours numeric(8,2) not null default 0,
  add column if not exists overtime_amount numeric(14,2) not null default 0,
  add column if not exists absence_days numeric(6,2) not null default 0,
  add column if not exists absence_deduction numeric(14,2) not null default 0,
  add column if not exists paid_leave_days numeric(6,2) not null default 0,
  add column if not exists unpaid_leave_days numeric(6,2) not null default 0,
  add column if not exists unpaid_leave_deduction numeric(14,2) not null default 0,
  add column if not exists late_minutes integer not null default 0;

alter table public.employee_salaries
  drop constraint if exists employee_salaries_hours_check,
  drop constraint if exists employee_salaries_days_check;

alter table public.employee_salaries
  add constraint employee_salaries_hours_check
    check (overtime_hours >= 0 and overtime_hours <= 1000),
  add constraint employee_salaries_days_check
    check (
      absence_days >= 0 and absence_days <= 31
      and paid_leave_days >= 0 and paid_leave_days <= 31
      and unpaid_leave_days >= 0 and unpaid_leave_days <= 31
    );

comment on column public.employee_salaries.day_rate is
  'أجر اليوم وقت الحفظ — محفوظ عشان الكشف مايتغيّرش لو إعدادات الشركة اتغيّرت.';
comment on column public.employee_salaries.overtime_amount is
  'قيمة الإضافي = ساعات × (الأساس ÷ أيام الأساس ÷ ٨) × معامل الإضافي.';
comment on column public.employee_salaries.absence_deduction is
  'خصم الغياب = أيام الغياب × أجر اليوم × معامل خصم الغياب.';
comment on column public.employee_salaries.unpaid_leave_deduction is
  'خصم الإجازة غير المدفوعة = أيام × أجر اليوم.';
comment on column public.employee_salaries.late_minutes is
  'دقايق التأخير عن ساعة بداية العمل — تقرير فقط، مفيش خصم.';

-- ---------------------------------------------------------------------------
-- ٣) دالة المدخلات (مفيش فلوس محسوبة هنا)
-- ---------------------------------------------------------------------------

create or replace function public.employee_payroll_inputs(
  p_company_id uuid,
  p_employee_id uuid,
  p_month date
)
returns table (
  days_in_month integer,
  day_basis text,
  fixed_days integer,
  overtime_multiplier numeric,
  absence_day_factor numeric,
  unpaid_leave_factor numeric,
  base_salary numeric,
  present_days numeric,
  absence_days numeric,
  paid_leave_days numeric,
  unpaid_leave_days numeric,
  late_minutes integer
)
language sql
stable
as $$
  with company as (
    select
      c.payroll_day_basis,
      c.payroll_fixed_days,
      c.overtime_multiplier,
      c.absence_day_factor,
      c.unpaid_leave_factor,
      c.timezone,
      cs.work_start_time
    from public.companies c
    left join public.company_settings cs on cs.company_id = c.id
    where c.id = p_company_id
  ),
  span as (
    select
      date_trunc('month', p_month)::date as first_day,
      (date_trunc('month', p_month) + interval '1 month - 1 day')::date as last_day
  ),
  employee as (
    select e.base_salary
    from public.employees e
    where e.id = p_employee_id and e.company_id = p_company_id
  ),
  attendance as (
    select
      count(*) filter (
        where ar.status in ('present', 'late')
      )::numeric as present_days,
      count(*) filter (
        where ar.status = 'absent'
      )::numeric as absence_days,
      count(*) filter (
        where ar.status = 'leave' and coalesce(ar.leave_paid, true)
      )::numeric as paid_leave_days,
      count(*) filter (
        where ar.status = 'leave' and not coalesce(ar.leave_paid, true)
      )::numeric as unpaid_leave_days,
      coalesce(
        sum(
          greatest(
            0,
            floor(
              extract(
                epoch from (
                  (timezone(company.timezone, ar.check_in_time))::time
                  - company.work_start_time
                )
              ) / 60
            )
          )
        ) filter (where ar.check_in_time is not null),
        0
      )::integer as late_minutes
    from public.attendance_records ar
    cross join company
    cross join span
    where ar.company_id = p_company_id
      and ar.employee_id = p_employee_id
      and ar.date between span.first_day and span.last_day
  )
  select
    (span.last_day - span.first_day + 1)::integer as days_in_month,
    company.payroll_day_basis as day_basis,
    company.payroll_fixed_days as fixed_days,
    company.overtime_multiplier as overtime_multiplier,
    company.absence_day_factor as absence_day_factor,
    company.unpaid_leave_factor as unpaid_leave_factor,
    coalesce(employee.base_salary, 0)::numeric as base_salary,
    attendance.present_days,
    attendance.absence_days,
    attendance.paid_leave_days,
    attendance.unpaid_leave_days,
    attendance.late_minutes
  from span
  cross join company
  left join employee on true
  cross join attendance;
$$;

comment on function public.employee_payroll_inputs(uuid, uuid, date) is
  'مدخلات حساب الراتب لموظف في شهر: إعدادات الشركة + أيام الحضور/الغياب/الإجازات + دقايق التأخير. الحساب المالي في التطبيق (PayrollCalculator).';

grant execute on function public.employee_payroll_inputs(uuid, uuid, date) to authenticated;

commit;
