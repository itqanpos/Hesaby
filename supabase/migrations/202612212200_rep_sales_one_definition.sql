-- ============================================================================
-- Migration : 202612212200_rep_sales_one_definition.sql
-- Purpose   : تعريف واحد للفاتورة المحسوبة في تطبيق المندوب، ونافذة «اليوم»
--             بتوقيت الشركة، وخصم الفاتورة موزّع على بنودها.
--
-- المشكلة (2026-12-21، شاشة 582): نفس الحساب ونفس اللحظة أعطى:
--   الرئيسية 260 / 7 فواتير · التقارير › عام 260 / 7 · سجل الفواتير 210 / 6
--   و«أفضل المنتجات» 280 أكبر من إجمالي المبيعات 260.
-- الأسباب:
--   1. تلات تعريفات مختلفة للفاتورة المحسوبة:
--        get_rep_dashboard  : status <> 'cancelled'   (بيحسب المسودات)
--        get_rep_reports    : status <> 'cancelled'   (نفسه)
--        get_rep_sales      : status <> 'draft'       (بيحسب الملغية!)
--      الفاتورة الناقصة في السجل كانت **مسودة** بـ50 ج.م.
--   2. نافذة «اليوم»: الرئيسية كانت بتستخدم date_trunc('day', now()) = يوم UTC،
--      والتقارير بتوقيت الشركة، والسجل بياخد النافذة من ساعة جهاز المندوب.
--   3. «أفضل المنتجات» كانت بتجمع sale_items.line_total (قبل الخصم) وتقارنه
--      بـ sales.total (بعد الخصم) — فالرقم يطلع أكبر من الإجمالي.
--
-- القرار (محمد، 2026-12-21 22:11):
--   • الفاتورة المحسوبة = **مؤكدة بس** (status = 'confirmed'). المسودة مش
--     بيعة، والملغية تتشال من السجل كمان.
--   • نافذة «اليوم» بتوقيت الشركة في التلاتة، مصدر واحد.
--   • بنود الفاتورة بتتحسب بعد توزيع الخصم بنسبة قيمتها، فمجموع البنود
--     ≤ إجمالي المبيعات دايمًا.
--   • التعريف في مكان واحد: `rep_confirmed_sales` + `company_day_window`.
--
-- مفيش تغيير schema ولا داتا. كل الدوال create or replace، والـgrants بتتعاد
-- زي ما هي.
--
-- v2 (2026-12-21 22:14): `recent_sales` في `get_rep_dashboard` كانت بتقرا
-- `s.invoice_number` من ناتج `rep_confirmed_sales` اللي مكانش بيرجّعه.
-- اتصلح بإضافة `invoice_number` لناتج الدالة، و`recent_sales` بقت بتقرا منها
-- لوحدها من غير join. و`returns` رجع لمقارنة `date` (العمود `date` أصلاً).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) توقيت الشركة: تاريخ «النهارده» ونافذة الأيام
-- ---------------------------------------------------------------------------
create or replace function public.company_timezone(p_company_id uuid)
returns text
language sql
stable
security definer
set search_path to 'public'
as $function$
  select coalesce(
    nullif(btrim((select c.timezone from public.companies c where c.id = p_company_id)), ''),
    'Africa/Cairo'
  );
$function$;

create or replace function public.company_today(p_company_id uuid)
returns date
language sql
stable
security definer
set search_path to 'public'
as $function$
  select (now() at time zone public.company_timezone(p_company_id))::date;
$function$;

-- نافذة [from_ts, to_ts) لتاريخين بتوقيت الشركة. `null` في الطرف = مفتوح.
create or replace function public.company_day_window(
  p_company_id uuid,
  p_from_date date default null,
  p_to_date date default null
)
returns table (from_ts timestamptz, to_ts timestamptz)
language sql
stable
security definer
set search_path to 'public'
as $function$
  select
    case when p_from_date is null then null
         else (p_from_date::timestamp
               at time zone public.company_timezone(p_company_id)) end,
    case when p_to_date is null then null
         else ((p_to_date + 1)::timestamp
               at time zone public.company_timezone(p_company_id)) end;
$function$;

-- ---------------------------------------------------------------------------
-- 2) التعريف الواحد: مبيعات المندوب المؤكدة في نافذة
-- ---------------------------------------------------------------------------
-- الدالة دي بتترجع بنوع مختلف عن أي نسخة سابقة، فبتتشال الأول.
drop function if exists public.rep_confirmed_sales(uuid, uuid, timestamptz, timestamptz);

create or replace function public.rep_confirmed_sales(
  p_company_id uuid,
  p_sales_rep_id uuid,
  p_from_ts timestamptz default null,
  p_to_ts timestamptz default null
)
returns table (
  id uuid,
  invoice_number text,
  total numeric,
  subtotal numeric,
  discount numeric,
  tax_amount numeric,
  sale_date timestamptz,
  customer_id uuid
)
language sql
stable
security definer
set search_path to 'public'
as $function$
  select s.id,
         s.invoice_number,
         coalesce(s.total, 0),
         coalesce(s.subtotal, 0),
         coalesce(s.discount, 0),
         coalesce(s.tax_amount, 0),
         s.sale_date,
         s.customer_id
  from public.sales s
  where s.company_id   = p_company_id
    and s.sales_rep_id = p_sales_rep_id
    and s.status       = 'confirmed'
    and (p_from_ts is null or s.sale_date >= p_from_ts)
    and (p_to_ts   is null or s.sale_date <  p_to_ts);
$function$;

-- ---------------------------------------------------------------------------
-- 3) لوحة المندوب: نفس التعريف + يوم الشركة
-- ---------------------------------------------------------------------------
create or replace function public.get_rep_dashboard(p_company_id uuid, p_sales_rep_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  v_today     date := public.company_today(p_company_id);
  v_month_day date := date_trunc('month', public.company_today(p_company_id))::date;
  v_from      timestamptz;
  v_to        timestamptz;
  v_m_from    timestamptz;
  v_m_to      timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  select w.from_ts, w.to_ts into v_from, v_to
    from public.company_day_window(p_company_id, v_today, v_today) w;
  select w.from_ts, w.to_ts into v_m_from, v_m_to
    from public.company_day_window(p_company_id, v_month_day, v_today) w;

  return (
    select jsonb_build_object(
      'today_sales', coalesce((
        select sum(total) from public.rep_confirmed_sales(
          p_company_id, p_sales_rep_id, v_from, v_to)
      ), 0),
      'today_invoices', coalesce((
        select count(*) from public.rep_confirmed_sales(
          p_company_id, p_sales_rep_id, v_from, v_to)
      ), 0),
      'today_collections', coalesce((
        select sum(amount) from public.customer_payments
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and created_at  >= v_from
          and created_at  <  v_to
      ), 0),
      'month_sales', coalesce((
        select sum(total) from public.rep_confirmed_sales(
          p_company_id, p_sales_rep_id, v_m_from, v_m_to)
      ), 0),
      'customers_count', coalesce((
        select count(*) from public.customers
        where company_id = p_company_id
      ), 0),
      'monthly_target', coalesce((
        select r.target
        from public.sales_reps sr
        join public.reps r on r.id = sr.rep_id
        where sr.id = p_sales_rep_id
        limit 1
      ), 0),
      'recent_sales', coalesce((
        select jsonb_agg(row_to_json(x)) from (
          select s.invoice_number as title, s.total as amount, s.sale_date as date
          from public.rep_confirmed_sales(p_company_id, p_sales_rep_id, null, null) s
          order by s.sale_date desc limit 3
        ) x
      ), '[]'::jsonb),
      'recent_payments', coalesce((
        select jsonb_agg(row_to_json(x)) from (
          select amount, created_at as date
          from public.customer_payments
          where company_id   = p_company_id
            and sales_rep_id = p_sales_rep_id
          order by created_at desc limit 3
        ) x
      ), '[]'::jsonb)
    )
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 4) تقارير المندوب: نفس التعريف + خصم موزّع على البنود
-- ---------------------------------------------------------------------------
create or replace function public.get_rep_reports(p_company_id uuid, p_sales_rep_id uuid, p_from_date date, p_to_date date)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  v_tz      text := public.company_timezone(p_company_id);
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select w.from_ts, w.to_ts into v_from_ts, v_to_ts
    from public.company_day_window(p_company_id, p_from_date, p_to_date) w;

  return (
    with
      v_sales as (
        select * from public.rep_confirmed_sales(
          p_company_id, p_sales_rep_id, v_from_ts, v_to_ts)
      ),
      v_payments as (
        select cp.id, cp.amount, cp.method, cp.created_at, cp.customer_id
        from public.customer_payments cp
        where cp.company_id   = p_company_id
          and cp.sales_rep_id = p_sales_rep_id
          and (v_from_ts is null or cp.created_at >= v_from_ts)
          and (v_to_ts   is null or cp.created_at <  v_to_ts)
      ),
      v_returns as (
        select sr.id, sr.total
        from public.sale_returns sr
        where sr.company_id   = p_company_id
          and sr.sales_rep_id = p_sales_rep_id
          and sr.status       = 'confirmed'
          and (p_from_date is null or sr.return_date >= p_from_date)
          and (p_to_date   is null or sr.return_date <= p_to_date)
      )
    select jsonb_build_object(
      'sales_total',       coalesce((select sum(total)   from v_sales), 0),
      'sales_count',       coalesce((select count(*)     from v_sales), 0),
      'collections_total', coalesce((select sum(amount)  from v_payments), 0),
      'collections_count', coalesce((select count(*)     from v_payments), 0),
      'returns_total',     coalesce((select sum(total)   from v_returns), 0),
      'returns_count',     coalesce((select count(*)     from v_returns), 0),
      'net_total',
        coalesce((select sum(total)  from v_sales), 0)
        - coalesce((select sum(total) from v_returns), 0),
      'daily_sales', coalesce((
        select jsonb_agg(row_to_json(d) order by d.day) from (
          select (sale_date at time zone v_tz)::date as day,
                 sum(total) as total, count(*) as invoices
          from v_sales group by (sale_date at time zone v_tz)::date
        ) d
      ), '[]'::jsonb),
      'by_method', coalesce((
        select jsonb_agg(row_to_json(m) order by m.total desc) from (
          select method, sum(amount) as total, count(*) as count
          from v_payments group by method
        ) m
      ), '[]'::jsonb),
      -- البنود بعد توزيع خصم الفاتورة بنسبة قيمة كل بند، فمجموعها ≤ الإجمالي.
      'top_products', coalesce((
        select jsonb_agg(row_to_json(p) order by p.total desc) from (
          select si.product_id, pr.name as product_name,
                 sum(si.quantity) as qty,
                 sum(si.line_total * case
                       when v.subtotal > 0
                         then (v.subtotal - v.discount) / v.subtotal
                       else 1 end) as total
          from public.sale_items si
          join v_sales v on v.id = si.sale_id
          join public.products pr on pr.id = si.product_id
          group by si.product_id, pr.name limit 5
        ) p
      ), '[]'::jsonb),
      'top_customers', coalesce((
        select jsonb_agg(row_to_json(c) order by c.total desc) from (
          select s.customer_id, cu.name as customer_name,
                 sum(s.total) as total, count(*) as invoices
          from v_sales s
          join public.customers cu on cu.id = s.customer_id
          where s.customer_id is not null
          group by s.customer_id, cu.name limit 5
        ) c
      ), '[]'::jsonb),
      'debts_total', coalesce((
        select sum(balance) from public.customers
        where company_id = p_company_id and is_active = true and balance > 0
      ), 0),
      'debts', coalesce((
        select jsonb_agg(row_to_json(dd) order by dd.balance desc) from (
          select c.id as customer_id, c.name as customer_name, c.balance, c.phone
          from public.customers c
          where c.company_id = p_company_id and c.is_active = true and c.balance > 0
          order by c.balance desc limit 20
        ) dd
      ), '[]'::jsonb)
    )
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 5) سجل الفواتير: مؤكدة بس، والنافذة بتوقيت الشركة
--    بارامترين جداد للتاريخ (يوم) — لو اتبعتوا هما اللي يحكموا، والقديم
--    (timestamptz) بيفضل شغال للنسخ القديمة من التطبيق.
-- ---------------------------------------------------------------------------
drop function if exists public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer);

create or replace function public.get_rep_sales(
  p_company_id uuid,
  p_sales_rep_id uuid,
  p_from_date timestamptz default null,
  p_to_date timestamptz default null,
  p_search text default null,
  p_limit integer default 100,
  p_from_day date default null,
  p_to_day date default null
)
returns table (
  id uuid,
  invoice_number text,
  customer_id uuid,
  customer_name text,
  sale_date timestamp with time zone,
  subtotal numeric,
  discount numeric,
  total numeric,
  paid_amount numeric,
  payment_status text,
  status text,
  item_count integer,
  confirmed_at timestamp with time zone
)
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_from timestamptz := p_from_date;
  v_to   timestamptz := p_to_date;
begin
  if not (coalesce(public.current_sales_rep_id(p_company_id) = p_sales_rep_id, false)
          or public.has_company_role(p_company_id, array['owner','admin','manager'])) then
    raise exception 'الوصول لمبيعات المندوب ده مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

  -- تاريخ يومين (من التطبيق الجديد): النافذة بتتحسب بتوقيت الشركة هنا.
  if p_from_day is not null or p_to_day is not null then
    select w.from_ts, w.to_ts into v_from, v_to
      from public.company_day_window(p_company_id, p_from_day, p_to_day) w;
  end if;

  return query
    select
      s.id,
      s.invoice_number,
      s.customer_id,
      coalesce(c.name, 'عميل نقدي'),
      s.sale_date,
      coalesce(s.subtotal, 0),
      coalesce(s.discount, 0),
      coalesce(s.total, 0),
      coalesce(s.paid_amount, 0),
      s.payment_status,
      s.status,
      coalesce((select count(*) from public.sale_items si where si.sale_id = s.id), 0)::integer,
      s.confirmed_at
    from public.sales s
    left join public.customers c on c.id = s.customer_id
    where s.company_id = p_company_id
      and s.sales_rep_id = p_sales_rep_id
      and s.status = 'confirmed'
      and (v_from is null or s.sale_date >= v_from)
      and (v_to   is null or s.sale_date <  v_to)
      and (
        p_search is null or p_search = ''
        or s.invoice_number ilike '%' || p_search || '%'
        or coalesce(c.name, '') ilike '%' || p_search || '%'
      )
    order by s.sale_date desc
    limit p_limit;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 6) الصلاحيات زي ما هي
-- ---------------------------------------------------------------------------
revoke all on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer, date, date) from public, anon;
grant execute on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer, date, date) to authenticated, service_role;

revoke all on function public.get_rep_dashboard(uuid, uuid) from public, anon;
grant execute on function public.get_rep_dashboard(uuid, uuid) to authenticated, service_role;

revoke all on function public.get_rep_reports(uuid, uuid, date, date) from public, anon;
grant execute on function public.get_rep_reports(uuid, uuid, date, date) to authenticated, service_role;

revoke all on function public.company_timezone(uuid) from public, anon;
grant execute on function public.company_timezone(uuid) to authenticated, service_role;

revoke all on function public.company_today(uuid) from public, anon;
grant execute on function public.company_today(uuid) to authenticated, service_role;

revoke all on function public.company_day_window(uuid, date, date) from public, anon;
grant execute on function public.company_day_window(uuid, date, date) to authenticated, service_role;

revoke all on function public.rep_confirmed_sales(uuid, uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.rep_confirmed_sales(uuid, uuid, timestamptz, timestamptz) to authenticated, service_role;

commit;
