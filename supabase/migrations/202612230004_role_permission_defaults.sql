-- 202612230004_role_permission_defaults.sql
--
-- الافتراضي «الممنوع» لكل دور، بدل ما كان للكاشير بس.
--
-- الخلفية: `company_members.denied_permissions` قايمة ممنوع، وفاضية = كل
-- الصلاحيات. قبل الملف ده، تريجر واحد بس (apply_cashier_permission_defaults)
-- كان بيمسك الكاشير. يعني أدمن ومدير وأمين مخزن كانوا معاهم كل حاجة.
--
-- اللي بيتغير:
--   ١) دالة واحدة `role_denied_permissions(role)` فيها قايمة الممنوع لكل دور.
--   ٢) التريجر بيستخدمها لكل الأدوار ما عدا المالك (المالك دايمًا true في
--      has_permission، فقايمته مالهاش معنى).
--   ٣) صلاحية جديدة `members.roles` = تغيير دور عضو. الأدمن بيضيف ويشوف
--      الأعضاء بس مش بيغيّر أدوار حد.
--
-- اللي مابيتغيرش: نفس منطق التريجر القديم — بيشتغل على الإنشاء وعند تغيير
-- الدور بس، وبيسيب أي قايمة حد عدّلها بإيده (مش فاضية) زي ما هي.
--
-- الأعضاء الموجودين: التريجر مش بيرجع لورا. تطبيق المصفوفة عليهم في ملف
-- منفصل في اتجاه واحد (supabase/oneoff/20261223_role_defaults_backfill.sql).
--
-- آمن يتنفذ أكتر من مرة. مفيش أي كتابة على بيانات هنا.

begin;

-- ---------------------------------------------------------------------------
-- ١) قايمة الممنوع لكل دور
-- ---------------------------------------------------------------------------
create or replace function public.role_denied_permissions(p_role text)
returns text[]
language sql
immutable
as $function$
  select case p_role
    -- الكاشير: زي ما هو بالحرف، مفيش تغيير على قايمته.
    when 'cashier' then array[
      'payroll.view', 'payroll.manage', 'employees.manage',
      'members.view', 'members.manage', 'members.roles',
      'settings.company', 'settings.branches',
      'reports.financial', 'reports.export',
      'customers.manage', 'cash.manage_accounts'
    ]
    -- المدير العام: كل حاجة إلا تغيير أدوار الأعضاء.
    when 'admin' then array[
      'members.roles'
    ]
    -- المدير: التشغيل والتقارير، من غير محاسبة ولا رواتب ولا إعدادات
    -- ولا أعضاء. بيشوف الموظفين بس.
    when 'manager' then array[
      'accounting.view', 'accounting.manage',
      'payroll.view', 'payroll.manage',
      'employees.manage',
      'members.view', 'members.manage', 'members.roles',
      'settings.company', 'settings.branches'
    ]
    -- أمين المخزن: مخزون ومنتجات ومشتريات وموردين + تقارير المخزون.
    -- ممنوع من البيع والمرتجعات والخزنة والمصروفات والرواتب والأعضاء
    -- والإعدادات والتقارير المالية والمحاسبة.
    when 'inventory_clerk' then array[
      'pos.use',
      'sales.view', 'sales.create', 'sales.edit', 'sales.confirm',
      'sales.cancel', 'sales.delete', 'sales.print',
      'returns.view', 'returns.create', 'returns.cancel',
      'customers.manage', 'customers.record_payment',
      'cash.view', 'cash.write', 'cash.manage_accounts',
      'cash.manage_categories', 'shifts.view', 'shifts.write',
      'employees.view', 'employees.manage',
      'payroll.view', 'payroll.manage',
      'expenses.view', 'expenses.manage',
      'reports.sales', 'reports.financial', 'reports.cash',
      'reports.export',
      'accounting.view', 'accounting.manage',
      'settings.company', 'settings.branches',
      'members.view', 'members.manage', 'members.roles'
    ]
    -- المالك: مفيش قايمة (has_permission بترجع true له دايمًا).
    else array[]::text[]
  end;
$function$;

comment on function public.role_denied_permissions(text) is
  'قايمة الصلاحيات الممنوعة الافتراضية لكل دور. فاضية للمالك.';

-- ---------------------------------------------------------------------------
-- ٢) التريجر: نفس فكرة القديم، لكل الأدوار
-- ---------------------------------------------------------------------------
create or replace function public.apply_role_permission_defaults()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_defaults text[];
begin
  -- المالك مالوش قايمة ممنوع.
  if new.role = 'owner' then
    return new;
  end if;

  -- التعديل العادي (من غير تغيير الدور) مايتلمسش.
  if tg_op = 'UPDATE' and new.role is not distinct from old.role then
    return new;
  end if;

  -- اللي عدّله صاحبه بإيده بيتسيب زي ما هو.
  if new.denied_permissions is not null
     and cardinality(new.denied_permissions) > 0 then
    return new;
  end if;

  v_defaults := public.role_denied_permissions(new.role);
  if cardinality(v_defaults) > 0 then
    new.denied_permissions := v_defaults;
  end if;

  return new;
end;
$function$;

comment on function public.apply_role_permission_defaults() is
  'BEFORE INSERT/role-change: gives the role its default denied list when denied_permissions is empty. SECURITY DEFINER.';

drop trigger if exists trg_company_members_cashier_defaults
  on public.company_members;

drop trigger if exists trg_company_members_role_defaults
  on public.company_members;

create trigger trg_company_members_role_defaults
before insert or update on public.company_members
for each row
execute function public.apply_role_permission_defaults();

-- الدالة القديمة بقت من غير تريجر. بنسيبها موجودة لحد ما نتأكد إن مفيش
-- حاجة بتناديها، وبعدين تتشال في ميجريشن تاني.
comment on function public.apply_cashier_permission_defaults() is
  'مهجورة — اتشال تريجرها لصالح apply_role_permission_defaults. متستخدمهاش.';

-- ---------------------------------------------------------------------------
-- ٣) تغيير دور عضو = صلاحية members.roles
--    نفس فكرة guard_company_member_role، بس بتخص أي تغيير في الدور مش
--    المالك بس.
-- ---------------------------------------------------------------------------
create or replace function public.guard_member_role_permission()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
begin
  if new.role is not distinct from old.role then
    return new;
  end if;

  -- ميجريشنز أو SQL editor: مفيش مستخدم.
  if auth.uid() is null then
    return new;
  end if;

  if public.is_platform_admin() then
    return new;
  end if;

  -- المالك بيعمل اللي عايزه.
  if public.has_company_role(new.company_id, array['owner']) then
    return new;
  end if;

  if not public.has_permission(new.company_id, 'members.roles') then
    raise exception 'تغيير دور عضو محتاج صلاحية «تغيير الأدوار». كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

drop trigger if exists trg_company_members_role_permission
  on public.company_members;

create trigger trg_company_members_role_permission
before update on public.company_members
for each row
execute function public.guard_member_role_permission();

revoke all on function public.role_denied_permissions(text) from public, anon;
grant execute on function public.role_denied_permissions(text) to authenticated, service_role;

commit;
