-- 202612182200_signup_company_email_confirmed_gate.sql
--
-- إنشاء شركة من حساب بريده مش متأكد — ممنوع على مستوى الداتابيز.
--
-- قرار محمد 18 ديسمبر: تسجيل الشركة الجديدة بحساب جوجل أو بإيميل وباسورد.
-- إظهار/إخفاء زرار في الواجهة مش حماية: أي حد بيقدر ينادي الـRPC مباشرة.
--
-- الشرط على auth.users.email_confirmed_at مش على المزوّد:
--   * جوجل بيرجّع البريد متأكد دايمًا → مفيش خطوة زيادة على مسار جوجل.
--   * الإيميل/باسورد بيبقى متأكد بعد ما المستخدم يفتح لينك التأكيد.
--   * الشرط على المزوّد كان هيبقى غلط بعد ربط الحسابين: الحساب الواحد بيبقى
--     فيه identity جوجل وidentity إيميل، وraw_app_meta_data.provider بيفضل
--     اللي اتسجل بيه أول مرة.
--
-- قبل التشغيل قارن التعريف الحي باللي تحت (القاعدة الحية فيها انحراف عن
-- الريبو):
--   select pg_get_functiondef('public.create_my_company(text)'::regprocedure);
-- لو فيه اختلاف، خد التعريف الحي وزوّد عليه بلوك (4) بس.
--
-- بعد التشغيل:
--   select pg_get_functiondef('public.create_my_company(text)'::regprocedure)
--     like '%email_confirmed_at%' as gate_present;   -- لازم true

begin;

-- create_my_company(text)
CREATE OR REPLACE FUNCTION public.create_my_company(p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user_id    uuid;
  v_company_id uuid;
begin
  -- ---- 1) Identity ----
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Not authenticated'
      using errcode = '42501';
  end if;

  -- ---- 2) Input validation ----
  if p_name is null or char_length(trim(p_name)) < 1 then
    raise exception 'Company name is required'
      using errcode = '22023';
  end if;

  if char_length(trim(p_name)) > 200 then
    raise exception 'Company name is too long (max 200 characters)'
      using errcode = '22023';
  end if;

  -- ---- 3) Idempotency guard ----
  -- One owned company per user through this RPC. Team members who join via
  -- an invitation keep using the invite flow, not this function.
  if exists (
    select 1
      from public.company_members
     where user_id    = v_user_id
       and role       = 'owner'
       and is_active  = true
  ) then
    raise exception 'User already owns a company'
      using errcode = '23505';
  end if;

  -- ---- 4) Verified identity ----
  -- صاحب الشركة لازم بريده متأكد. الشرط على email_confirmed_at مش على
  -- المزوّد: جوجل بيرجّع البريد متأكد دايمًا، والإيميل/باسورد بيبقى متأكد
  -- بعد لينك التأكيد. الشرط على المزوّد غلط بعد ربط الحسابين، لأن الحساب
  -- الواحد بيبقى فيه identity جوجل وidentity إيميل.
  if not exists (
    select 1
      from auth.users u
     where u.id = v_user_id
       and u.email_confirmed_at is not null
  ) then
    raise exception 'Email is not confirmed yet'
      using errcode = '42501';
  end if;

  -- ---- 5) Create the company ----
  insert into public.companies (name)
  values (trim(p_name))
  returning id into v_company_id;

  -- ---- 6) Owner membership ----
  insert into public.company_members (company_id, user_id, role)
  values (v_company_id, v_user_id, 'owner');

  -- ---- 7) Default branch ----
  -- The POS and most flows require at least one active branch. We create a
  -- sensible default so the user is immediately productive.
  insert into public.branches (company_id, name)
  values (v_company_id, 'الفرع الرئيسي');

  return v_company_id;
end;
$function$;
revoke all on function public.create_my_company(text) from public, anon;
grant execute on function public.create_my_company(text) to authenticated, service_role;


-- تحقق سريع: حساب بدون بريد متأكد المفروض ياخد 42501
-- (بيتجرّب من التطبيق أو من SQL Editor بحساب مستخدم، مش من هنا).

commit;
