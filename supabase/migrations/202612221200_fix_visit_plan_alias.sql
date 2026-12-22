-- 202612221200_fix_visit_plan_alias.sql
--
-- إصلاح عاجل: get_company_visit_plan وget_company_customer_assignments كانوا
-- بيرتّبوا بـpr.full_name وpr مش alias موجود في الاستعلام (الاسم جاي من
-- auth.users u)، فالدالة كانت بترجع:
--   42P01: missing FROM-clause entry for table "pr"
-- يعني تاب «خطة اليوم» في شاشة الزيارات كان بيفشل على الإنتاج.
--
-- الإصلاح: الترتيب على نفس تعبير اسم المندوب المستخدم في الـselect.
-- الملف الأصلي 202612220001rep... اتصلح كمان عشان إعادة بناء القاعدة من
-- الميجريشنز تطلع صح من أول مرة.

begin;

CREATE OR REPLACE FUNCTION public.get_company_visit_plan(p_company_id uuid, p_date date DEFAULT CURRENT_DATE, p_sales_rep_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(plan_id uuid, plan_date date, sales_rep_id uuid, sales_rep_name text, customer_id uuid, customer_name text, phone text, balance numeric, last_visit_at timestamp with time zone, visit_weekday smallint, source text, status text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
declare
  v_date date := coalesce(p_date, current_date);
  v_rep  record;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  for v_rep in
    select sr.id
      from public.sales_reps sr
     where sr.company_id = p_company_id
       and sr.is_active = true
       and (p_sales_rep_id is null or sr.id = p_sales_rep_id)
  loop
    perform public.ensure_rep_visit_plan(p_company_id, v_rep.id, v_date);
  end loop;

  return query
  select pl.id,
         pl.plan_date,
         pl.sales_rep_id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         cr.visit_weekday,
         pl.source,
         pl.status
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    join public.sales_reps sr
      on sr.id = pl.sales_rep_id and sr.company_id = pl.company_id
    left join auth.users u
      on u.id = sr.user_id
    left join public.customer_reps cr
      on cr.customer_id = pl.customer_id and cr.sales_rep_id = pl.sales_rep_id
    left join lateral (
      select max(v.visit_date) as last_visit_at
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
    ) lv on true
   where pl.company_id = p_company_id
     and pl.plan_date = v_date
     and pl.status in ('planned', 'done')
     and (p_sales_rep_id is null or pl.sales_rep_id = p_sales_rep_id)
   order by coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'), coalesce(c.balance, 0) desc, c.name;
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_company_customer_assignments(p_company_id uuid)
 RETURNS TABLE(customer_id uuid, sales_rep_id uuid, sales_rep_name text, visit_weekday smallint, is_active boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  select cr.customer_id,
         cr.sales_rep_id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         cr.visit_weekday,
         sr.is_active
    from public.customer_reps cr
    join public.sales_reps sr
      on sr.id = cr.sales_rep_id and sr.company_id = cr.company_id
    left join auth.users u
      on u.id = sr.user_id
   where cr.company_id = p_company_id
   order by cr.customer_id, coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم');
end;
$function$;

commit;
