-- 202612230003_report_collections_and_rep_sales.sql
--
-- دالتين قراءة بس، للمساعد داخل التطبيق:
--   ١) report_collections   — إجمالي تحصيلات العملاء في فترة (لكل الشركة).
--   ٢) report_rep_sales     — مبيعات كل مندوب في فترة.
--
-- ليه دالة في الداتابيز مش تجميع في التطبيق: أرقام المساعد لازم تطابق
-- أرقام التقارير بالحرف، والتجميع في التطبيق بيتفرّق عن التقارير مع الوقت.
--
-- **مفيش أي كتابة هنا**: مفيش insert/update/delete، ومفيش تغيير على أي جدول.
-- اليوم بيتحسب بتوقيت الشركة عبر company_day_window زي باقي التقارير، والفترة
-- نص مفتوحة [from, to) عشان مايتحسبش يوم مرتين.
--
-- التعريفات (مهمة، ومكتوبة عشان تتراجع):
--   • التحصيلات = مجموع صفوف customer_payments في الفترة. المرتجعات النقدية
--     للعميل مش بتتسجل في الجدول ده، فهي مش مطروحة.
--   • مبيعات المندوب = الفواتير المؤكدة اللي عليها sales_rep_id للمندوب، بنفس
--     تعريف rep_confirmed_sales الموجود. أي فاتورة من غير مندوب بتظهر في صف
--     «بدون مندوب» عشان مجموع الصفوف يساوي إجمالي مبيعات الفترة.

begin;

-- ---------------------------------------------------------------------------
-- ١) تحصيلات فترة
-- ---------------------------------------------------------------------------
create or replace function public.report_collections(
  p_company_id uuid,
  p_from_date  date default null,
  p_to_date    date default null
)
returns table (
  collections_total numeric,
  collections_count bigint
)
language plpgsql
stable
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'reports.financial')) then
    raise exception 'التقارير المالية مسحوبة من حسابك (reports.financial). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;

  select w.from_ts, w.to_ts into v_from_ts, v_to_ts
    from public.company_day_window(p_company_id, p_from_date, p_to_date) w;

  return query
    select coalesce(sum(cp.amount), 0)::numeric, count(*)::bigint
    from public.customer_payments cp
    where cp.company_id = p_company_id
      and (v_from_ts is null or cp.created_at >= v_from_ts)
      and (v_to_ts   is null or cp.created_at <  v_to_ts);
end;
$function$;

-- ---------------------------------------------------------------------------
-- ٢) مبيعات كل مندوب
-- ---------------------------------------------------------------------------
create or replace function public.report_rep_sales(
  p_company_id uuid,
  p_from_date  date default null,
  p_to_date    date default null
)
returns table (
  sales_rep_id uuid,
  rep_name     text,
  sales_total  numeric,
  sales_count  bigint
)
language plpgsql
stable
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'reports.financial')) then
    raise exception 'التقارير المالية مسحوبة من حسابك (reports.financial). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;

  select w.from_ts, w.to_ts into v_from_ts, v_to_ts
    from public.company_day_window(p_company_id, p_from_date, p_to_date) w;

  return query
    select s.sales_rep_id,
           coalesce(r.name, 'بدون مندوب'),
           coalesce(sum(s.total), 0)::numeric,
           count(*)::bigint
    from public.sales s
    left join public.sales_reps sr
           on sr.id = s.sales_rep_id
          and sr.company_id = p_company_id
    left join public.reps r
           on r.id = sr.rep_id
    where s.company_id = p_company_id
      and s.status     = 'confirmed'
      and (v_from_ts is null or s.sale_date >= v_from_ts)
      and (v_to_ts   is null or s.sale_date <  v_to_ts)
    group by s.sales_rep_id, r.name
    order by 3 desc;
end;
$function$;

revoke all on function public.report_collections(uuid, date, date) from public, anon;
grant execute on function public.report_collections(uuid, date, date) to authenticated, service_role;

revoke all on function public.report_rep_sales(uuid, date, date) from public, anon;
grant execute on function public.report_rep_sales(uuid, date, date) to authenticated, service_role;

commit;
