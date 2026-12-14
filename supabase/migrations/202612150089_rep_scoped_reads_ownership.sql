-- ============================================================================
-- 202612150089_rep_scoped_reads_ownership.sql
--
-- مقترح — **مش منفذ**. للمراجعة قبل أي تشغيل على الإنتاج.
--
-- المشكلة: أربع دوال قراءة بتاخد `p_sales_rep_id` من العميل وبتتحقق بس إن
-- المُنادي عضو في الشركة. أي عضو (كاشير مثلًا) يقدر يقرا أرقام أي مندوب:
-- لوحة المندوب، زياراته، مرتجعاته، وأهدافه وعمولاته.
--
-- الحل: نفس فحص العضوية زي ما هو، وبعده فحص ملكية: p_sales_rep_id لازم يكون
-- المندوب بتاع المُنادي نفسه (`current_sales_rep_id`)، أو المُنادي owner/admin/
-- manager في نفس الشركة.
--
-- **الأجسام منقولة من الإنتاج 2026-12-14 بـpg_get_functiondef**، مش من
-- الـbaseline. المقارنة مع baseline 2026-12-12:
--   * get_rep_dashboard: مطابق.
--   * get_rep_returns: مطابق.
--   * get_rep_targets_commissions_base: مطابق.
--   * get_rep_visits: **مختلف** — الإنتاج فيه تحويل حدود التاريخ بتوقيت
--     الشركة (v_tz, v_from_ts, v_to_ts) بدل مقارنة ::date. النسخة دي محافظة
--     على الفيكس، ومش بترجّعه.
--
-- مفيش تغيير في أي جدول أو سياسة أو بيانات. دوال وصلاحيات بس.
-- ============================================================================

begin;

-- توقيعات لازم تكون موجودة بنفس الشكل، وإلا الملف يفشل قبل أي تعديل.
do $$
declare
  v_missing text;
begin
  select string_agg(s, ', ') into v_missing
    from unnest(array[
      'public.get_rep_dashboard(uuid,uuid)',
      'public.get_rep_visits(uuid,uuid,date,date)',
      'public.get_rep_returns(uuid,uuid,date,date)',
      'public.get_rep_targets_commissions_base(uuid,uuid)'
    ]) s
   where to_regprocedure(s) is null;

  if v_missing is not null then
    raise exception 'missing function signature(s): %', v_missing;
  end if;

  if to_regprocedure('public.current_sales_rep_id(uuid)') is null then
    raise exception 'public.current_sales_rep_id(uuid) is missing';
  end if;

  if to_regprocedure('public.has_company_role(uuid,text[])') is null then
    raise exception 'public.has_company_role(uuid,text[]) is missing';
  end if;
end $$;

-- get_rep_dashboard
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
$function$;

revoke all on function public.get_rep_dashboard(uuid, uuid) from public, anon;
grant execute on function public.get_rep_dashboard(uuid, uuid) to authenticated, service_role;

-- get_rep_visits
CREATE OR REPLACE FUNCTION public.get_rep_visits(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, visit_date timestamp with time zone, latitude numeric, longitude numeric, purpose text, notes text)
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
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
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

  return query
    select
      v.id, v.customer_id, c.name as customer_name, v.visit_date,
      v.latitude, v.longitude, v.purpose, v.notes
    from public.sales_rep_visits v
    left join public.customers c
      on c.id = v.customer_id and c.company_id = v.company_id
    where v.company_id    = p_company_id
      and v.sales_rep_id  = p_sales_rep_id
      and (v_from_ts is null or v.visit_date >= v_from_ts)
      and (v_to_ts   is null or v.visit_date <  v_to_ts)
    order by v.visit_date desc;
end;
$function$;

revoke all on function public.get_rep_visits(uuid, uuid, date, date) from public, anon;
grant execute on function public.get_rep_visits(uuid, uuid, date, date) to authenticated, service_role;

-- get_rep_returns
CREATE OR REPLACE FUNCTION public.get_rep_returns(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, return_number text, return_date timestamp with time zone, total numeric, status text, refund_method text, customer_id uuid, customer_name text, sale_id uuid, invoice_number text, notes text)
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

  return query
    select
      sr.id, sr.return_number, sr.return_date::timestamptz, sr.total,
      sr.status, sr.refund_method, sr.customer_id,
      c.name as customer_name, sr.sale_id, s.invoice_number, sr.notes
    from public.sale_returns sr
    left join public.customers c
      on c.id = sr.customer_id and c.company_id = sr.company_id
    left join public.sales s
      on s.id = sr.sale_id and s.company_id = sr.company_id
    where sr.company_id    = p_company_id
      and sr.sales_rep_id  = p_sales_rep_id
      and (p_from_date is null or sr.return_date >= p_from_date)
      and (p_to_date   is null or sr.return_date <= p_to_date)
    order by sr.return_date desc, sr.created_at desc;
end;
$function$;

revoke all on function public.get_rep_returns(uuid, uuid, date, date) from public, anon;
grant execute on function public.get_rep_returns(uuid, uuid, date, date) to authenticated, service_role;

-- get_rep_targets_commissions_base
CREATE OR REPLACE FUNCTION public.get_rep_targets_commissions_base(p_company_id uuid, p_sales_rep_id uuid)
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
      v_period as (
        select
          date_trunc('month', now())::date as month_start,
          (date_trunc('month', now()) + interval '1 month - 1 day')::date as month_end,
          now()::date as today
      ),
      v_rep as (
        select
          sr.id as sales_rep_id,
          coalesce(r.target, 0) as target,
          coalesce(r.commission, 0) as commission_rate
        from public.sales_reps sr
        left join public.reps r on r.id = sr.rep_id
        where sr.id = p_sales_rep_id
          and sr.company_id = p_company_id
        limit 1
      ),
      v_sales as (
        select date_trunc('month', sale_date)::date as month,
               sum(total) as gross_sales, count(*) as invoices
        from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= date_trunc('month', now()) - interval '5 months'
        group by date_trunc('month', sale_date)::date
      ),
      v_returns as (
        select date_trunc('month', return_date)::date as month,
               sum(total) as returns
        from public.sale_returns
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status       = 'confirmed'
          and return_date >= date_trunc('month', now()) - interval '5 months'
        group by date_trunc('month', return_date)::date
      ),
      v_monthly as (
        select
          coalesce(s.month, r.month) as month,
          coalesce(s.gross_sales, 0) as gross_sales,
          coalesce(r.returns, 0) as returns,
          coalesce(s.invoices, 0) as invoices,
          (coalesce(s.gross_sales, 0) - coalesce(r.returns, 0)) as net_sales
        from v_sales s
        full outer join v_returns r on r.month = s.month
      )
    select jsonb_build_object(
      'target',            coalesce((select target          from v_rep), 0),
      'commission_rate',   coalesce((select commission_rate from v_rep), 0),
      'current_month',     (select to_char(month_start, 'YYYY-MM') from v_period),
      'current_gross_sales', coalesce((
        select gross_sales from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_returns', coalesce((
        select returns from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_net_sales', coalesce((
        select net_sales from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_invoices', coalesce((
        select invoices from v_monthly where month = (select month_start from v_period)
      ), 0),
      'days_in_month',     (select extract(day from month_end)::int from v_period),
      'days_elapsed',      (select extract(day from today)::int from v_period),
      'monthly_history', coalesce((
        select jsonb_agg(row_to_json(m) order by m.month desc) from (
          select to_char(month, 'YYYY-MM') as month,
                 gross_sales, returns, net_sales, invoices
          from v_monthly order by month desc limit 6
        ) m
      ), '[]'::jsonb)
    )
  );
end;
$function$;

revoke all on function public.get_rep_targets_commissions_base(uuid, uuid) from public, anon;
grant execute on function public.get_rep_targets_commissions_base(uuid, uuid) to authenticated, service_role;

commit;

-- ---------------------------------------------------------------------------
-- تحقق بعد التنفيذ (استعلام لوحده)
-- ---------------------------------------------------------------------------
-- المتوقع: الأربع دوال موجودة، والـanon مش قادر ينفذهم.
--
--   select p.oid::regprocedure::text as fn,
--          has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can,
--          has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_can
--     from pg_proc p
--     join pg_namespace n on n.oid = p.pronamespace
--    where n.nspname = 'public'
--      and p.proname in ('get_rep_dashboard','get_rep_visits','get_rep_returns',
--                        'get_rep_targets_commissions_base')
--    order by 1;
