-- ============================================================================
-- 202612253100_create_my_company_main_warehouse.sql
--
-- **عيب بوابة إطلاق (المسار: شركة جديدة):** `create_my_company` بتعمل الشركة
-- والعضوية والفرع الافتراضي بس — **بلا أي مخزن**. و`create_purchase` (وكذلك
-- البيع) بيرفعوا `no_main_warehouse` لما الفرع مالوش مخزن رئيسي، فأول فاتورة
-- شراء أو أول بيعة بتفشل. المستخدم مش عنده أي إشارة إنه لازم يعمل مخزن من
-- شاشة الفروع الأول.
--
-- الحل: المخزن الرئيسي بيتزرع مع الفرع الافتراضي في نفس الدالة.
--
-- **قبل التنفيذ (ديفوبس):** الجسم ده من نسخة الحي المسحوبة 2026-12-20.
-- لو `pg_get_functiondef('public.create_my_company')` اتغير بعد كده، ابنِ
-- الملف من تعريف الحي الحالي مش من النسخة دي.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.create_my_company(p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user_id    uuid;
  v_company_id uuid;
  v_branch_id  uuid;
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
  values (v_company_id, 'الفرع الرئيسي')
  returning id into v_branch_id;

  -- ---- 8) المخزن الرئيسي ----
  -- الشركة كانت بتتعمل بفرع وبلا أي مخزن، و`create_purchase`/البيع بيرفعوا
  -- `no_main_warehouse` لو مفيش مخزن رئيسي — يعني أول فاتورة شراء أو أول
  -- بيعة بتفشل من غير سبب واضح للمستخدم. بنزرع المخزن مع الفرع الافتراضي.
  insert into public.warehouses (company_id, branch_id, name, kind)
  values (v_company_id, v_branch_id, 'المخزن الرئيسي', 'main');

  return v_company_id;
end;
$function$;

commit;
