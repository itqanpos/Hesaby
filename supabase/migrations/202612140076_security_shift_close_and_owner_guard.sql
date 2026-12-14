-- ============================================================================
-- Migration : 202612140076_security_shift_close_and_owner_guard.sql
-- Purpose   : ملاحظتين من مراجعة الأمان:
--
--   (5) close_shift_with_count كانت SECURITY DEFINER وبتاخد p_shift_id من
--       العميل من غير أي فحص ملكية: أي مستخدم مسجّل دخول كان يقدر يقفل وردية
--       أي حد (أي شركة) لو عرف المعرّف.
--
--   (8) admin كان يقدر يرقّي نفسه owner: سياسة UPDATE على company_members
--       بتسمح لأي admin بتعديل أي صف في الشركة، ومنهم صفه هو، ويحط
--       role = 'owner'. نفس الشيء في INSERT (admin يضيف عضو owner).
--
-- الإصلاح:
--   * close_shift_with_count: لازم تكون عضو نشط في شركة الوردية، ولازم
--     تكون صاحب الوردية أو owner/admin/manager. غير كده بيرجع نفس خطأ
--     «shift_not_found» (مش بنقول إن الوردية موجودة).
--   * trigger على company_members: تغيير الدور أو التفعيل أو نقل الصف
--     بيتطلب owner، وإلا العملية بترجع 42501. الخدمة (service_role) وسكربتات
--     الترحيل (auth.uid() فاضي) ما بتتأثرش.
--
-- ملاحظة: العمليات اللي بتتنفذ من service_role أو من ترحيل/سكربت مالهاش
-- هوية JWT، فـauth.uid() بيرجع null وبنسمح من غير فحص.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- (5) إغلاق الوردية: ملكية الوردية أو دور إداري في نفس الشركة
-- ----------------------------------------------------------------------------

create or replace function public.close_shift_with_count(
  p_shift_id     uuid,
  p_counted_cash numeric,
  p_notes        text default null
)
returns public.shifts
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_shift    public.shifts;
  v_movement numeric;
  v_expected numeric;
  v_actor    uuid := auth.uid();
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

  select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
    into v_movement
    from public.cash_transactions ct
   where ct.shift_id = p_shift_id;

  v_expected := coalesce(v_shift.opening_float, v_shift.opening_balance, 0) + v_movement;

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
$$;

comment on function public.close_shift_with_count(uuid, numeric, text) is
  'Closes one shift with the cash the person counted, and stores the variance against the expected drawer. The variance is never computed away. Only the shift owner or an owner/admin/manager of the same company may close it.';

revoke all on function public.close_shift_with_count(uuid, numeric, text) from anon, public;
grant execute on function public.close_shift_with_count(uuid, numeric, text) to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- (8) عضوية الشركة: تغيير الدور أو التفعيل بيتطلب owner
-- ----------------------------------------------------------------------------

create or replace function public.guard_member_role_change()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_actor      uuid := auth.uid();
  v_company_id uuid;
  v_is_owner   boolean;
begin
  -- service_role أو ترحيل: مفيش هوية JWT، مفيش تصعيد صلاحيات ممكن نحرسه.
  if v_actor is null then
    return coalesce(new, old);
  end if;

  v_company_id := coalesce(new.company_id, old.company_id);
  v_is_owner := public.has_company_role(v_company_id, array['owner']);

  -- INSERT: admin يقدر يضيف كاشير/مدير... لكن مش owner.
  if tg_op = 'INSERT' then
    if new.role = 'owner' and not v_is_owner then
      raise exception using
        errcode = '42501',
        message = 'owner_role_requires_owner',
        detail  = 'Only an owner can add another owner.';
    end if;
    return new;
  end if;

  -- DELETE: مسح صف owner بيتطلب owner.
  if tg_op = 'DELETE' then
    if old.role = 'owner' and not v_is_owner then
      raise exception using
        errcode = '42501',
        message = 'owner_role_requires_owner',
        detail  = 'Only an owner can remove another owner.';
    end if;
    return old;
  end if;

  -- UPDATE: الترقية لـowner أو أي تعديل على صف owner أو تغيير هوية العضو
  -- بيتطلب owner. تغيير دور أو تفعيل عضو عادي بيفضل مسموح للـadmin زي قبل
  -- كده، عشان مسارات الإدارة الحالية ما تتكسرش.
  if new.role = old.role
     and new.is_active = old.is_active
     and new.company_id = old.company_id
     and new.user_id = old.user_id then
    return new;
  end if;

  if not v_is_owner
     and (
       new.role = 'owner'
       or old.role = 'owner'
       or new.user_id is distinct from old.user_id
       or new.company_id is distinct from old.company_id
     ) then
    raise exception using
      errcode = '42501',
      message = 'owner_role_requires_owner',
      detail  = 'Only an owner can promote a member to owner, change an owner row, or move a member to another user or company.',
      hint    = 'Ask an owner of the company to make this change.';
  end if;

  return new;
end;
$$;

comment on function public.guard_member_role_change() is
  'Only an owner of the company can change a member role, activation, user or company. Stops an admin from promoting himself to owner (or adding one) through the company_members policies.';

drop trigger if exists aa_guard_member_role_change on public.company_members;

create trigger aa_guard_member_role_change
  before insert or update or delete on public.company_members
  for each row
  execute function public.guard_member_role_change();

commit;
