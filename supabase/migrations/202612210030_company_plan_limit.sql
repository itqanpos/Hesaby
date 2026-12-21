-- 202612210030_company_plan_limit.sql
-- ٣ منطقها مختلف — company_plan_limit(p_company_id uuid, p_kind text)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.company_plan_limit(p_company_id uuid, p_kind text)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           -- الديمو مفتوح لأي حد من أي متصفح، والحساب واحد بيتشارك فيه
           -- الكل. سقف ثابت معناه إن أول عدد قليل من الزوار بيقفلوه.
           when exists (
                  select 1
                    from public.company_members m
                    join auth.users u on u.id = m.user_id
                   where m.company_id = p_company_id
                     and u.email = 'demo@hesaby.app'
                )
           then null
           -- نفس جسم الإنتاج: عمود الشركة لو موجود، وإلا عمود الخطة.
           else coalesce(
                  case p_kind
                    when 'users'    then c.max_users
                    when 'branches' then c.max_branches
                    when 'reps'     then c.max_reps
                    when 'products' then c.max_products
                    when 'devices'  then c.max_devices
                  end,
                  case p_kind
                    when 'users'    then sp.max_users
                    when 'branches' then sp.max_branches
                    when 'reps'     then sp.max_reps
                    when 'products' then sp.max_products
                    when 'devices'  then sp.max_devices
                  end
                )
         end
    from public.companies c
    left join lateral (
      select s.*
        from public.subscription_plans s
       where s.id::text = c.plan_id
          or s.name    = c.plan_id
          or s.tier    = c.plan_id
       order by (s.id::text = c.plan_id or s.name = c.plan_id) desc,
                s.is_active desc,
                s.sort_order asc
       limit 1
    ) sp on true
   where c.id = p_company_id;
$function$;

-- md5(prosrc) على الحي: e77baf17a9a73e48100e4e9421325804
