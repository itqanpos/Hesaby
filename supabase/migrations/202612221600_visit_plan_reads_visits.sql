-- 202612221600_visit_plan_reads_visits.sql
--
-- «خطة اليوم» لتاريخ ماضي كانت بتقرا من rep_visit_plan بس. بعد ما منعنا توليد
-- خطط بأثر رجعي، الأيام اللي فاتت بقت فاضية. القاعدة الجديدة: اليوم اللي فات
-- يبان فيه اللي اتزار فعلًا — بنقرا sales_rep_visits كمان (source='visit',
-- status='done')، وأي صف خطة لسه موجود زي ما هو.
-- شريط الأسبوع كان أصلًا بياخد done من sales_rep_visits، فمش محتاج تعديل.

begin;

create or replace function public.get_company_visit_plan(
    p_company_id uuid,
    p_date date default current_date,
    p_sales_rep_id uuid default null
)
returns table(
    plan_id uuid,
    plan_date date,
    sales_rep_id uuid,
    sales_rep_name text,
    customer_id uuid,
    customer_name text,
    phone text,
    balance numeric,
    last_visit_at timestamp with time zone,
    visit_weekday smallint,
    source text,
    status text
)
language plpgsql
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_date date := coalesce(p_date, current_date);
  v_rep  record;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- مفيش توليد لتاريخ ماضي: الأيام اللي فاتت بتتقري من الزيارات المسجلة.
  if v_date >= current_date then
    for v_rep in
      select sr.id
        from public.sales_reps sr
       where sr.company_id = p_company_id
         and sr.is_active = true
         and (p_sales_rep_id is null or sr.id = p_sales_rep_id)
    loop
      perform public.ensure_rep_visit_plan(p_company_id, v_rep.id, v_date);
    end loop;
  end if;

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
  union all
  -- زيارات فعلية في اليوم ده مالهاش صف خطة (الأيام اللي فاتت).
  select v.id,
         v.visit_date::date,
         v.sales_rep_id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         v.visit_date,
         cr.visit_weekday,
         'visit'::text,
         'done'::text
    from public.sales_rep_visits v
    join public.customers c
      on c.id = v.customer_id and c.company_id = v.company_id
    join public.sales_reps sr
      on sr.id = v.sales_rep_id and sr.company_id = v.company_id
    left join auth.users u
      on u.id = sr.user_id
    left join public.customer_reps cr
      on cr.customer_id = v.customer_id and cr.sales_rep_id = v.sales_rep_id
   where v.company_id = p_company_id
     and v.visit_date::date = v_date
     and (p_sales_rep_id is null or v.sales_rep_id = p_sales_rep_id)
     and not exists (
       select 1 from public.rep_visit_plan pl2
        where pl2.company_id = p_company_id
          and pl2.plan_date = v_date
          and pl2.sales_rep_id = v.sales_rep_id
          and pl2.customer_id = v.customer_id
     )
   -- ترتيب بالأرقام: UNION ما بيقبلش أسماء أعمدة مخرجات هنا.
   order by 4, 8 desc, 6;
end;
$function$;

commit;
