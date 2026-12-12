-- ============================================================================
-- 202612120049_statement_and_rep_date_bounds_by_company_timezone.sql
--
-- نفس إصلاح 048 لكن على التلات دوال اللي كانت بتستخدم `::date` على عمود
-- timestamptz:
--   get_customer_statement  →  s.sale_date::date   و  cp.created_at::date
--   get_rep_collections     →  cp.created_at::date
--   get_rep_reports         →  s.sale_date::date   و  cp.created_at::date
--
-- المشكلة: `x.sale_date::date` بيستخدم **توقيت الجلسة** (UTC على Supabase)،
-- مش توقيت الشركة. يعني فاتورة الساعة 00:30 القاهرة (22:30 UTC من اليوم
-- اللي قبله) كانت بتتحسب على اليوم الغلط. في `get_customer_statement` ده
-- كشف حساب بيطلع للعميل، فالتاريخ الغلط فيه بيطلع بره الشركة.
--
-- الإصلاح: حدود timestamptz محسوبة بتوقيت الشركة (`companies.timezone`)،
-- ومقارنة مباشرة مع العمود (sargable):
--   v_from_ts := (p_from_date::timestamp at time zone v_tz)
--   v_to_ts   := ((p_to_date + 1)::timestamp at time zone v_tz)
--   and x.sale_date   >= v_from_ts
--   and x.sale_date   <  v_to_ts
--
-- مفيش تحويل على أي عمود، ومفيش `::date` في أي مقارنة.
--
-- ملاحظة مقصودة: في `get_rep_reports` تجميع `daily_sales` اليومي بقى
-- `(sale_date at time zone v_tz)::date` بدل `sale_date::date`، عشان حدود
-- اليوم في التجميع تبقى بنفس توقيت الشركة (ده مش مقارنة، بس نفس الغلط).
--
-- أعمدة `date` (زي `sale_returns.return_date`) سايبينها زي ما هي — مقارنة
-- date بـdate سليمة ومحتاجة أي تحويل.
--
-- مفيش تغيير في الاسم ولا التوقيع ولا الصلاحيات ولا في أي حساب — بس حدود التاريخ.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.get_customer_statement(p_company_id uuid, p_customer_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(entry_type text, entry_id uuid, entry_date timestamp with time zone, ref_number text, method text, amount numeric, paid_amount numeric, remaining numeric, notes text)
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

  -- حدود بتوقيت الشركة: `sale_date::date` كان بيستخدم توقيت الجلسة (UTC)،
  -- فكان بيحسب فواتير 00:00–02:00 القاهرة على اليوم اللي قبله.
  v_from_ts := case when p_from_date is null then null
                    else (p_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when p_to_date is null then null
                    else ((p_to_date + 1)::timestamp at time zone v_tz) end;

  return query
    select
      'sale'::text as entry_type, s.id as entry_id,
      s.sale_date::timestamptz as entry_date,
      s.invoice_number as ref_number, null::text as method,
      s.total as amount, s.paid_amount as paid_amount,
      (s.total - s.paid_amount) as remaining, s.notes as notes
    from public.sales s
    where s.company_id  = p_company_id
      and s.customer_id = p_customer_id
      and s.status      = 'confirmed'
      and (v_from_ts is null or s.sale_date >= v_from_ts)
      and (v_to_ts   is null or s.sale_date <  v_to_ts)

    union all

    select
      'payment'::text as entry_type, cp.id as entry_id,
      cp.created_at as entry_date, null::text as ref_number,
      cp.method as method, cp.amount as amount,
      null::numeric as paid_amount, null::numeric as remaining,
      cp.notes as notes
    from public.customer_payments cp
    where cp.company_id  = p_company_id
      and cp.customer_id = p_customer_id
      and (v_from_ts is null or cp.created_at >= v_from_ts)
      and (v_to_ts   is null or cp.created_at <  v_to_ts)

    order by entry_date asc;
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_rep_collections(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, amount numeric, method text, reference text, notes text, created_at timestamp with time zone)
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

  return query
    select
      cp.id, cp.customer_id, c.name as customer_name,
      cp.amount, cp.method, cp.reference, cp.notes, cp.created_at
    from public.customer_payments cp
    left join public.customers c
      on c.id = cp.customer_id and c.company_id = cp.company_id
    where cp.company_id    = p_company_id
      and cp.sales_rep_id  = p_sales_rep_id
      and (v_from_ts is null or cp.created_at >= v_from_ts)
      and (v_to_ts   is null or cp.created_at <  v_to_ts)
    order by cp.created_at desc;
end;
$function$;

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
$function$;

commit;
