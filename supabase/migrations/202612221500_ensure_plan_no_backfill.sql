-- 202612221500_ensure_plan_no_backfill.sql
--
-- ensure_rep_visit_plan كانت بتولّد خطة لأي تاريخ، حتى لو فات. وضع «الأسبوع»
-- في شاشة الزيارات كان بيناديها للأيام الماضية، فبتتولد صفوف 'auto' بأثر
-- رجعي وحالتها 'planned'، وبعد لحظة بتتحسب «فاتت» في تاب المتابعة.
-- القاعدة الجديدة: مفيش توليد لتاريخ قبل النهاردة (ترجع 0).
-- الأيام الماضية في الشاشة بتتقري من sales_rep_visits.

begin;

CREATE OR REPLACE FUNCTION public.ensure_rep_visit_plan(p_company_id uuid, p_sales_rep_id uuid, p_date date DEFAULT CURRENT_DATE)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
declare
  v_date  date := coalesce(p_date, current_date);
  v_dow   smallint;
  v_count integer := 0;
begin
  -- مفيش توليد بأثر رجعي: خطة يوم فات ما بتتولدش. «فاتت» في المتابعة معناها
  -- خطة اتولدت في يومها وعدّى اليوم من غير زيارة، مش خطة اتولدت بعد ما اليوم
  -- خلص. الأيام الماضية بتتقري من sales_rep_visits.
  if v_date < current_date then
    return 0;
  end if;

  v_dow := extract(dow from v_date)::smallint;

  insert into public.rep_visit_plan
    (company_id, sales_rep_id, customer_id, plan_date, source)
  select p_company_id, p_sales_rep_id, c.id, v_date, 'auto'
    from public.customers c
   where c.company_id = p_company_id
     and c.is_active = true
     -- العميل يخص المندوب، أو لسه مش متوزّع على حد
     and (
       exists (
         select 1 from public.customer_reps cr
          where cr.customer_id = c.id
            and cr.sales_rep_id = p_sales_rep_id
       )
       or not exists (
         select 1 from public.customer_reps cr2
          where cr2.customer_id = c.id
       )
     )
     -- يوم الأسبوع
     and (
       exists (
         select 1 from public.customer_reps cr3
          where cr3.customer_id = c.id
            and cr3.sales_rep_id = p_sales_rep_id
            and cr3.visit_weekday = v_dow
       )
       or (
         not exists (
           select 1 from public.customer_reps cr4
            where cr4.customer_id = c.id
              and cr4.sales_rep_id = p_sales_rep_id
              and cr4.visit_weekday is not null
         )
         and (
           coalesce(c.balance, 0) > 0
           or not exists (
             select 1 from public.sales_rep_visits v
              where v.company_id = c.company_id
                and v.sales_rep_id = p_sales_rep_id
                and v.customer_id = c.id
                and v.visit_date >= v_date - interval '7 days'
           )
         )
       )
     )
     and not exists (
       select 1 from public.sales_rep_visits v2
        where v2.company_id = c.company_id
          and v2.sales_rep_id = p_sales_rep_id
          and v2.customer_id = c.id
          and v2.visit_date::date = v_date
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = p_sales_rep_id
          and pl.customer_id = c.id
          and pl.plan_date = v_date
     )
   order by coalesce(c.balance, 0) desc, c.name
   limit 20
  on conflict do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

commit;
