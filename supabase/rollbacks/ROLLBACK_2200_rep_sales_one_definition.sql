-- ============================================================================
-- Rollback : ROLLBACK_2200_rep_sales_one_definition.sql
-- Purpose  : يرجّع `get_rep_dashboard` و`get_rep_reports` و`get_rep_sales` لأجسامهم
--            الحالية في الحي بالحرف (كل دالة بتعريفها القديم للفاتورة المحسوبة)،
--            ويشيل الدوال المساعدة الجديدة.
--            مفيش أي داتا بتتغير: دوال بس.
--
--            **تحذير:** الرجوع بيرجّع كمان الاختلاف القديم: الرئيسية تحسب
--            المسودات، والسجل يعرض الملغية، و«أفضل المنتجات» تجمع قبل الخصم.
-- ============================================================================

begin;

drop function if exists public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer, date, date);

CREATE OR REPLACE FUNCTION public.get_rep_dashboard(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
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

  return (
    with
      v_today as (select date_trunc('day',   now()) as ts),
      v_month as (select date_trunc('month', now()) as ts)
    select jsonb_build_object(
      'today_sales', coalesce((
        select sum(total) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_today)
      ), 0),
      'today_invoices', coalesce((
        select count(*) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_today)
      ), 0),
      'today_collections', coalesce((
        select sum(amount) from public.customer_payments
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and created_at  >= (select ts from v_today)
      ), 0),
      'month_sales', coalesce((
        select sum(total) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_month)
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
          select invoice_number as title, total as amount, sale_date as date
          from public.sales
          where company_id   = p_company_id
            and sales_rep_id = p_sales_rep_id
            and status      <> 'cancelled'
          order by sale_date desc limit 3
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
$function$

CREATE OR REPLACE FUNCTION public.get_rep_reports(p_company_id uuid, p_sales_rep_id uuid, p_from_date date, p_to_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_tz      text;
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_ts := case when p_from_date is null then null
                    else (p_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when p_to_date is null then null
                    else ((p_to_date + 1)::timestamp at time zone v_tz) end;

  return (
    with
      v_sales as (
        select s.id, s.total, s.sale_date, s.customer_id
        from public.sales s
        where s.company_id   = p_company_id
          and s.sales_rep_id = p_sales_rep_id
          and s.status      <> 'cancelled'
          and s.sale_date   >= v_from_ts
          and s.sale_date   <  v_to_ts
      ),
      v_payments as (
        select cp.id, cp.amount, cp.method, cp.created_at, cp.customer_id
        from public.customer_payments cp
        where cp.company_id   = p_company_id
          and cp.sales_rep_id = p_sales_rep_id
          and cp.created_at   >= v_from_ts
          and cp.created_at   <  v_to_ts
      ),
      v_returns as (
        select sr.id, sr.total
        from public.sale_returns sr
        where sr.company_id   = p_company_id
          and sr.sales_rep_id = p_sales_rep_id
          and sr.status       = 'confirmed'
          and sr.return_date  between p_from_date and p_to_date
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
      'top_products', coalesce((
        select jsonb_agg(row_to_json(p) order by p.total desc) from (
          select si.product_id, pr.name as product_name,
                 sum(si.quantity) as qty, sum(si.line_total) as total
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
$function$

CREATE OR REPLACE FUNCTION public.get_rep_sales(p_company_id uuid, p_sales_rep_id uuid, p_from_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100)
 RETURNS TABLE(id uuid, invoice_number text, customer_id uuid, customer_name text, sale_date timestamp with time zone, subtotal numeric, discount numeric, total numeric, paid_amount numeric, payment_status text, status text, item_count integer, confirmed_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (coalesce(public.current_sales_rep_id(p_company_id) = p_sales_rep_id,
                   false)
          or public.has_company_role(p_company_id,
                                     array['owner','admin','manager'])) then
    raise exception 'الوصول لمبيعات المندوب ده مش مسموح لحسابك.'
      using errcode = '42501';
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
      coalesce((select count(*) from sale_items si where si.sale_id = s.id), 0)::integer,
      s.confirmed_at
    from sales s
    left join customers c on c.id = s.customer_id
    where s.company_id = p_company_id
      and s.sales_rep_id = p_sales_rep_id
      and s.status <> 'draft'
      and (p_from_date is null or s.sale_date >= p_from_date)
      and (p_to_date is null or s.sale_date <= p_to_date)
      and (
        p_search is null or p_search = ''
        or s.invoice_number ilike '%' || p_search || '%'
        or coalesce(c.name, '') ilike '%' || p_search || '%'
      )
    order by s.sale_date desc
    limit p_limit;
end;
$function$

drop function if exists public.rep_confirmed_sales(uuid, uuid, timestamptz, timestamptz);
drop function if exists public.company_day_window(uuid, date, date);
drop function if exists public.company_today(uuid);
drop function if exists public.company_timezone(uuid);

revoke all on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer) from public, anon;
grant execute on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer) to authenticated, service_role;

revoke all on function public.get_rep_dashboard(uuid, uuid) from public, anon;
grant execute on function public.get_rep_dashboard(uuid, uuid) to authenticated, service_role;

revoke all on function public.get_rep_reports(uuid, uuid, date, date) from public, anon;
grant execute on function public.get_rep_reports(uuid, uuid, date, date) to authenticated, service_role;

commit;
