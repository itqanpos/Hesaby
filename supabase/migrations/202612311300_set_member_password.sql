-- ============================================================================
-- 202612311300_set_member_password.sql
--
-- صاحب المحل/الأدمن يعيّن كلمة مرور جديدة لعضو من صفحة الفريق.
--
-- ليه دالة على القاعدة مش عميل: تغيير باسورد حساب تاني محتاج صلاحية
-- service_role (auth.admin.updateUserById). create_employee_user بيبني
-- الحساب بنفس الطريقة (insert في auth.users بـcrypt)، فبنفس المنطق هنا
-- بنحدّث encrypted_password بعد التحقق من الصلاحية جوه الدالة.
--
-- الأمان:
--   • user_id وشركة العضو من الصف نفسه — مفيش بارامتر يقدر المستخدم يزوّره.
--   • لازم المستدعي owner أو admin في نفس الشركة.
--   • الأدمن مايغيّرش باسورد المالك؛ المالك بس.
--   • search_path مثبّت وpgcrypto من schema extensions.
--   • التنفيذ لـauthenticated بس.
--
-- idempotent: create or replace + grants متكررة.
-- ============================================================================

begin;

create or replace function public.set_member_password(
  p_member_id uuid,
  p_password  text
)
returns void
language plpgsql
security definer
set search_path = public, auth, extensions, pg_temp
as $$
declare
  v_company uuid;
  v_user    uuid;
  v_role    text;
  v_uid     uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  select company_id, user_id, role
    into v_company, v_user, v_role
    from public.company_members
   where id = p_member_id;

  if v_company is null then
    raise exception 'العضو غير موجود' using errcode = '22023';
  end if;

  if not public.has_company_role(v_company, array['owner', 'admin']) then
    raise exception 'ليس لديك صلاحية لتعيين كلمة مرور هذا العضو'
      using errcode = '42501';
  end if;

  -- الأدمن مايغيّرش باسورد المالك — الملكية مش بتتخطى من شاشة الصلاحيات.
  if v_role = 'owner'
     and not public.has_company_role(v_company, array['owner']) then
    raise exception 'كلمة مرور المالك ما تتغيّرش إلا من المالك'
      using errcode = '42501';
  end if;

  if char_length(coalesce(p_password, '')) < 6 then
    raise exception 'كلمة المرور قصيرة جدًا (6 أحرف على الأقل)'
      using errcode = '22023';
  end if;

  update auth.users
     set encrypted_password = crypt(p_password, gen_salt('bf')),
         updated_at         = now()
   where id = v_user;
end;
$$;

comment on function public.set_member_password(uuid, text) is
  'يعيّن كلمة مرور جديدة لعضو من نفس الشركة. المالك أو الأدمن بس، والأدمن مايلمسش المالك.';

revoke all on function public.set_member_password(uuid, text) from public;
revoke all on function public.set_member_password(uuid, text) from anon;
grant execute on function public.set_member_password(uuid, text) to authenticated;

commit;
