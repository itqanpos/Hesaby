-- ============================================================================
-- 202612261500_live_definition_align_shift_and_gl.sql
--
-- **محاذاة الريبو مع الحي — ملفات بس، مفيش تنفيذ جديد على الحي.**
--
-- التلات تعريفات اللي تحت منقولة حرفيًا من `pg_get_functiondef` على قاعدة
-- الإنتاج، لأن نسخة الريبو منهم مختلفة:
--
--   1. `close_shift_with_count`  — الريبو (202612140076) فيه نسخة أقدم
--      (1734 حرف مقابل 2041 على الحي).
--   2. `guard_role_change`       — الحي فيه الدالة دي + تريجر
--      `trg_guard_role_change` على `company_members`، والريبو فيه اسم تاني
--      (`guard_member_role_change`) **مش موجود على الحي خالص**.
--   3. `gl_opening_balances`     — الريبو (202612140079) فيه نسخة أقدم
--      (277 حرف مقابل 537 على الحي).
--
-- كل التعريفات `create or replace` والتريجر بـ`drop … if exists` قبله، فالملف
-- idempotent: تشغيله تاني مايضربش خطأ ومايغيّرش أي سلوك.
--
-- مفيش أي DML هنا، ومفيش أي لمس لبيانات.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.close_shift_with_count(p_shift_id uuid, p_counted_cash numeric, p_notes text DEFAULT NULL::text)
 RETURNS shifts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_shift       public.shifts;
  v_movement    numeric;
  v_expected    numeric;
  v_has_opening boolean;
  v_actor       uuid := auth.uid();
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  -- الملكية: العضو النشط في نفس الشركة، وبعدها إما صاحب الوردية أو دور
  -- إداري. الرد واحد في الحالتين عشان ما نسرّبش وجود وردية لغير أعضاء الشركة.
  if v_actor is not null then
    if not public.is_company_member(v_shift.company_id) then
      raise exception using errcode = 'P0001', message = 'shift_not_found';
    end if;

    if v_shift.user_id is distinct from v_actor
       and not public.has_company_role(
             v_shift.company_id,
             array['owner', 'admin', 'manager']
           ) then
      raise exception using
        errcode = '42501',
        message = 'shift_not_yours',
        detail  = 'Only the person whose shift this is, or an owner/admin/manager of the company, can close it.',
        hint    = 'Ask a manager to close the shift.';
    end if;
  end if;

  if v_shift.status <> 'open' then
    raise exception using errcode = 'P0001', message = 'shift_already_closed';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception using errcode = 'P0001', message = 'counted_cash_required';
  end if;

  -- اللي بيتعد في الدرج هو حركات حسابات الكاش. بطاقة أو بنك أو إنستاباي
  -- مش موجودين في الدرج، فمش بيدخلوا في المتوقع.
  select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
    into v_movement
    from public.cash_transactions ct
    join public.cash_accounts ca on ca.id = ct.account_id
   where ct.shift_id = p_shift_id
     and ca.type     = 'cash';

  -- الوردية اللي ليها حركة افتتاحي: الافتتاحي داخل في الحركات خلاص.
  -- الوردية اللي ملهاش (قديمة، أو مفتوحة قبل ما التريجر يتنفذ): الأساس القديم.
  select exists (
    select 1 from public.cash_transactions ct
     where ct.shift_id = p_shift_id
       and ct.source_type = 'shift_opening'
  ) into v_has_opening;

  if v_has_opening then
    v_expected := v_movement;
  else
    v_expected := coalesce(v_shift.opening_float, v_shift.opening_balance, 0) + v_movement;
  end if;

  update public.shifts
     set status                  = 'closed',
         closed_at               = now(),
         opening_float           = coalesce(v_shift.opening_float, v_shift.opening_balance, 0),
         counted_cash            = p_counted_cash,
         expected_closing_balance = v_expected,
         actual_closing_balance  = p_counted_cash,
         variance                = p_counted_cash - v_expected,
         notes                   = coalesce(p_notes, v_shift.notes)
   where id = p_shift_id
  returning * into v_shift;

  return v_shift;
end;
$function$
CREATE OR REPLACE FUNCTION public.guard_role_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Direct DB access is always allowed (service role, migrations, SQL editor).
  if auth.uid() is null then
    return new;
  end if;

  -- نقل صف العضو لمستخدم تاني أو شركة تانية من غير تغيير الدور كان بيعدّي من
  -- الحارس كله: الحارس بيرجع على طول لما الدور زي ما هو. والنتيجة إن حد يقدر
  -- ياخد عضوية شركة مش بتاعته (أو يسيب عضويته لحد تاني) من غير أي فحص.
  if new.user_id is distinct from old.user_id
     or new.company_id is distinct from old.company_id then
    if not (
      public.is_platform_admin()
      or public.has_company_role(old.company_id, array['owner', 'admin'])
    ) then
      raise exception
        'Only an owner or admin can move a member to another user or company'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  -- Only concern ourselves with changes to the role.
  if new.role is not distinct from old.role then
    return new;
  end if;

  -- Promote-to-owner requires an existing owner in the same company.
  if new.role = 'owner' then
    if not exists (
      select 1
        from public.company_members m
       where m.company_id = new.company_id
         and m.user_id    = auth.uid()
         and m.is_active  = true
         and m.role       = 'owner'
    ) then
      raise exception
        'Only an existing owner can grant the owner role'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  -- Demote-from-owner also requires an existing owner (prevents removing
  -- the last owner implicitly; `guard_last_active_owner` covers the
  -- "leave zero owners" case separately).
  if old.role = 'owner' and new.role <> 'owner' then
    if not exists (
      select 1
        from public.company_members m
       where m.company_id = new.company_id
         and m.user_id    = auth.uid()
         and m.is_active  = true
         and m.role       = 'owner'
    ) then
      raise exception
        'Only an existing owner can remove the owner role'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  return new;
end;
$function$

-- التريجر اللي بينادي guard_role_change — مش موجود في الريبو.
drop trigger if exists trg_guard_role_change on public.company_members;
create trigger trg_guard_role_change
  before update on public.company_members
  for each row execute function public.guard_role_change();

CREATE OR REPLACE FUNCTION public.gl_opening_balances(p_company_id uuid)
 RETURNS TABLE(entry_id uuid, entry_date timestamp with time zone, entry_no bigint, debit_total numeric, credit_total numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
begin
  -- فحص العضوية: الدالة SECURITY DEFINER وبتاخد p_company_id من العميل، فمن
  -- غير السطر ده أي مستخدم مسجّل يقدر يقرا/يعدّل بيانات شركة تانية بمجرد ما
  -- يبعت الـid بتاعها. مفيش مستخدم (سيرفس رول/مايجريشن/محرر SQL) = مفيش فحص.
  if auth.uid() is not null
     and not (public.is_company_member(p_company_id)
              or public.is_platform_admin()) then
    raise exception 'PERMISSION_DENIED: المستخدم مش عضو في الشركة'
      using errcode = '42501';
  end if;

  return query
      select e.id,
             e.entry_date,
             e.entry_no,
             coalesce(sum(l.debit), 0),
             coalesce(sum(l.credit), 0)
        from public.gl_journal_entries e
        left join public.gl_journal_lines l on l.entry_id = e.id
       where e.id = public.gl_opening_entry_id(p_company_id)
       group by e.id, e.entry_date, e.entry_no;
end;
$function$
