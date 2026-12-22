-- 202612221400_followups_missed_window.sql
--
-- «متابعة» — تبويب missed: كان نافذة ثابتة 14 يوم. بقى بيستخدم p_days اللي
-- الشاشة بتبعته (7 افتراضيًا)، فالتاب يورّي اللي فات في الفترة المعروضة بس.
-- نفس جسم الدالة الحي، الفرق شرط واحد.

begin;

CREATE OR REPLACE FUNCTION public.get_company_visit_followups(p_company_id uuid, p_days integer DEFAULT 7, p_sales_rep_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(kind text, sales_rep_id uuid, sales_rep_name text, customer_id uuid, customer_name text, phone text, balance numeric, last_visit_at timestamp with time zone, last_outcome text, plan_id uuid, plan_date date)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
declare
  v_days integer := greatest(1, coalesce(p_days, 7));
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  select 'due'::text,
         sr.id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         null::uuid,
         null::date
    from public.sales_reps sr
    left join auth.users u on u.id = sr.user_id
    join public.customers c on c.company_id = sr.company_id
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = c.company_id
         and v.sales_rep_id = sr.id
         and v.customer_id = c.id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where sr.company_id = p_company_id
     and sr.is_active = true
     and (p_sales_rep_id is null or sr.id = p_sales_rep_id)
     and c.is_active = true
     and (
       exists (
         select 1 from public.customer_reps cr
          where cr.customer_id = c.id and cr.sales_rep_id = sr.id
       )
       or not exists (
         select 1 from public.customer_reps cr2 where cr2.customer_id = c.id
       )
     )
     and (
       coalesce(c.balance, 0) > 0
       or lv.last_visit_at is null
       or lv.last_visit_at < now() - make_interval(days => v_days)
     )
     and not exists (
       select 1 from public.sales_rep_visits vt
        where vt.company_id = c.company_id
          and vt.sales_rep_id = sr.id
          and vt.customer_id = c.id
          and vt.visit_date::date = current_date
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = sr.id
          and pl.customer_id = c.id
          and pl.plan_date = current_date
          and pl.status = 'done'
     )
   order by coalesce(c.balance, 0) desc, lv.last_visit_at nulls first
   limit 200;

  return query
  select 'missed'::text,
         pl.sales_rep_id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         pl.id,
         pl.plan_date
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    join public.sales_reps sr
      on sr.id = pl.sales_rep_id and sr.company_id = pl.company_id
    left join auth.users u on u.id = sr.user_id
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where pl.company_id = p_company_id
     and (p_sales_rep_id is null or pl.sales_rep_id = p_sales_rep_id)
     and pl.status = 'planned'
     and pl.plan_date < current_date
     -- نافذة الأيام اللي الشاشة بتبعتp_days، مش أرشيف: «فاتت» معناها فاتت في
     -- الفترة اللي بتبص عليها، مش كل خطة قديمة اتولدت في أي وقت.
     and pl.plan_date >= current_date - v_days
   order by pl.plan_date desc
   limit 200;
end;
$function$;

commit;
