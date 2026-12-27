create or replace function public.admin_rep_custody_stock_ledger(
  p_company_id uuid,
  p_rep_id     uuid,
  p_from       timestamptz default null,
  p_to         timestamptz default null
)
returns table (
  movement_id    uuid,
  moved_at       timestamptz,
  movement_type  text,
  quantity       numeric,
  unit_cost      numeric,
  value          numeric,
  balance_after  numeric,
  reference_type text,
  notes          text
)
language plpgsql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_warehouse uuid;
begin
  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  select sr.warehouse_id
    into v_warehouse
    from public.sales_reps sr
   where sr.id = p_rep_id
     and sr.company_id = p_company_id;

  if v_warehouse is null then
    return;
  end if;

  return query
    with base as (
      select sm.id,
             sm.created_at,
             sm.movement_type,
             sm.quantity,
             coalesce(sm.unit_cost, pr.cost_price, 0)::numeric as unit_cost,
             (sm.quantity * coalesce(sm.unit_cost, pr.cost_price, 0))::numeric as value,
             sm.reference_type,
             sm.notes
        from public.stock_movements sm
        join public.products pr on pr.id = sm.product_id
       where sm.company_id = p_company_id
         and sm.warehouse_id = v_warehouse
    ), running as (
      select b.*,
             sum(b.value) over (
               order by b.created_at, b.id
               rows between unbounded preceding and current row
             )::numeric as balance_after
        from base b
    )
    select r.id,
           r.created_at,
           r.movement_type,
           r.quantity,
           r.unit_cost,
           r.value,
           r.balance_after,
           r.reference_type,
           r.notes
      from running r
     where (p_from is null or r.created_at >= p_from)
       and (p_to is null or r.created_at < p_to)
     order by r.created_at desc, r.id desc;
end $function$;

create or replace function public.admin_rep_collection_summary(
  p_company_id uuid,
  p_rep_id     uuid
)
returns table (
  customers_count   integer,
  collections_total numeric
)
language plpgsql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_tz   text;
  v_from timestamptz;
  v_to   timestamptz;
begin
  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');
  v_from := ((now() at time zone v_tz)::date)::timestamp at time zone v_tz;
  v_to   := v_from + interval '1 day';

  return query
    select count(distinct cp.customer_id)::int,
           coalesce(sum(cp.amount), 0)::numeric(14,2)
      from public.customer_payments cp
     where cp.company_id = p_company_id
       and cp.sales_rep_id = p_rep_id
       and cp.created_at >= v_from
       and cp.created_at <  v_to;
end $function$;

revoke all on function public.admin_rep_custody_stock_ledger(uuid, uuid, timestamptz, timestamptz) from public, anon;
revoke all on function public.admin_rep_collection_summary(uuid, uuid) from public, anon;

grant execute on function public.admin_rep_custody_stock_ledger(uuid, uuid, timestamptz, timestamptz) to authenticated, service_role;
grant execute on function public.admin_rep_collection_summary(uuid, uuid) to authenticated, service_role;
