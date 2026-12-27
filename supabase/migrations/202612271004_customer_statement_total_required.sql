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
      (coalesce(s.total_required, s.total) - s.paid_amount) as remaining,
      s.notes as notes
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
commit;
