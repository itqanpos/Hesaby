-- 202612230008_device_revoke_self.sql
--
-- باج على الإنتاج (build 1396): المستخدم العادي لما يوصل حد الأجهزة بيتقفل
-- برّه حسابه ومفيش مخرج — الحذف كان لصاحب الشركة/المدير/أدمن المنصة بس،
-- فبيرجع `PostgresException(message: admin only, code: 42501)`.
--
-- القرار: **صاحب الجهاز يشيل جهازه هو**. ده المخرج الوحيد اللي يخلي أي مستخدم
-- يوصل الحد يقدر يفضل شغال من غير ما يستنى حد. المالك/المدير/أدمن المنصة
-- لسه بيشيلوا أي جهاز زي الأول.
--
-- «صاحبه» = أول مستخدم سجّله (`first_user_id`) أو آخر مستخدم استخدمه
-- (`last_user_id`). الاتنين مقبولين عشان جهاز الشركة اللي بيتنقل بين الموظفين
-- ما يبقاش محبوس على واحد منهم.
--
-- مفيش تغيير في التوقيع ولا في الصلاحيات على الدالة، ومفيش داتا بتتغير.
-- آمنة تتشغّل أكتر من مرة (`create or replace`).

begin;

create or replace function public.revoke_company_device(p_device_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_company uuid;
  v_first   uuid;
  v_last    uuid;
  v_actor   uuid := auth.uid();
begin
  if v_actor is null then
    raise exception 'PERMISSION_DENIED: محتاج مستخدم مسجّل'
      using errcode = '42501';
  end if;

  select company_id, first_user_id, last_user_id
    into v_company, v_first, v_last
    from public.company_devices
   where id = p_device_id
   for update;

  if v_company is null then
    raise exception 'NOT_FOUND: الجهاز مش موجود' using errcode = 'P0002';
  end if;

  -- صاحب الجهاز (أول مستخدم أو آخر مستخدم) بيشيله، أو مالك/مدير الشركة،
  -- أو أدمن المنصة.
  -- `coalesce` مقصود: لو العمودين فاضيين، مقارنة بـ NULL بترجع NULL،
  -- و`not (NULL)` مش TRUE — فالشرط كان بيعدّي بالغلط. كده الغلط يبقى FALSE.
  if not (
       coalesce(v_actor = v_first, false)
       or coalesce(v_actor = v_last, false)
       or public.is_platform_admin()
       or (
         public.is_company_member(v_company)
         and public.has_company_role(
           v_company, array['owner','admin','manager']
         )
       )
     ) then
    raise exception 'PERMISSION_DENIED: تقدر تشيل جهازك انت، أو كلّم مدير الشركة'
      using errcode = '42501';
  end if;

  update public.company_devices
     set removed_at = now(), removed_by = v_actor, updated_at = now()
   where id = p_device_id and removed_at is null;

  return jsonb_build_object(
    'ok', true, 'device_id', p_device_id,
    'usage', public.company_usage(v_company, 'devices'),
    'limit', public.company_plan_limit(v_company, 'devices')
  );
end;
$$;

comment on function public.revoke_company_device(uuid) is
  'حذف جهاز (removed_at). صاحبه أو مالك/مدير الشركة أو أدمن المنصة. بيوقف العد فورًا.';

commit;
