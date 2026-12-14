-- ============================================================================
-- Migration : 202612140074_gl_backfill_all.sql
-- Purpose   : A backfill that can be run once for every company.
--
-- gl_backfill_company checks company membership through auth.uid(), which is
-- null in the SQL Editor, so it can only be called from a signed-in app
-- session. This adds one entry point that works from the SQL Editor as well,
-- and reports per company and per document type.
--
-- Safe to run more than once: a document that already has an entry is skipped.
-- ============================================================================

begin;

create or replace function public._gl_backfill_company_core(
  p_company_id uuid,
  p_from timestamptz default null
)
returns table (document text, posted int, failed int)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_id  uuid;
  v_ok  int;
  v_bad int;
begin
  if not public.gl_ready(p_company_id) then
    return;
  end if;

  v_ok := 0; v_bad := 0;
  for v_id in
    select s.id from public.sales s
     where s.company_id = p_company_id and s.status = 'confirmed'
       and (p_from is null or s.sale_date >= p_from)
     order by s.sale_date
  loop
    begin
      if public.gl_post_sale(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'sale', v_id, sqlerrm);
    end;
  end loop;
  document := 'sales'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select r.id from public.sale_returns r
     where r.company_id = p_company_id and r.status = 'confirmed'
       and (p_from is null or r.return_date >= p_from::date)
     order by r.return_date
  loop
    begin
      if public.gl_post_sale_return(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'sale_return', v_id, sqlerrm);
    end;
  end loop;
  document := 'sale_returns'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select p.id from public.purchases p
     where p.company_id = p_company_id and p.status = 'confirmed'
       and (p_from is null or p.purchase_date >= p_from::date)
     order by p.purchase_date
  loop
    begin
      if public.gl_post_purchase(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'purchase', v_id, sqlerrm);
    end;
  end loop;
  document := 'purchases'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select x.id from public.expenses x
     where x.company_id = p_company_id
       and (p_from is null or x.expense_date >= p_from::date)
     order by x.expense_date
  loop
    begin
      if public.gl_post_expense(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'expense', v_id, sqlerrm);
    end;
  end loop;
  document := 'expenses'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select c.id from public.customer_payments c
     where c.company_id = p_company_id
       and (p_from is null or c.created_at >= p_from)
     order by c.created_at
  loop
    begin
      if public.gl_post_customer_payment(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'customer_payment', v_id, sqlerrm);
    end;
  end loop;
  document := 'customer_payments'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select sp.id from public.supplier_payments sp
     where sp.company_id = p_company_id
       and (p_from is null or sp.payment_date >= p_from::date)
     order by sp.payment_date
  loop
    begin
      if public.gl_post_supplier_payment(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'supplier_payment', v_id, sqlerrm);
    end;
  end loop;
  document := 'supplier_payments'; posted := v_ok; failed := v_bad; return next;

  v_ok := 0; v_bad := 0;
  for v_id in
    select es.id from public.employee_salaries es
     where es.company_id = p_company_id and es.paid_at is not null
       and (p_from is null or es.paid_at >= p_from)
     order by es.paid_at
  loop
    begin
      if public.gl_post_salary(v_id) is not null then v_ok := v_ok + 1; end if;
    exception when others then
      v_bad := v_bad + 1;
      perform public.gl_record_error(p_company_id, 'payroll', v_id, sqlerrm);
    end;
  end loop;
  document := 'payroll'; posted := v_ok; failed := v_bad; return next;
end;
$function$;

-- The client-facing one keeps its membership check and delegates.
create or replace function public.gl_backfill_company(
  p_company_id uuid,
  p_from timestamptz default null
)
returns table (document text, posted int, failed int)
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  return query select * from public._gl_backfill_company_core(p_company_id, p_from);
end;
$function$;

-- Every company at once. From the SQL Editor (no signed-in user) it covers all
-- companies; from the app it covers the companies the caller belongs to.
create or replace function public.gl_backfill_all(
  p_from timestamptz default null
)
returns table (
  company_id uuid,
  company_name text,
  document text,
  posted int,
  failed int
)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_company record;
  v_row     record;
begin
  for v_company in
    select c.id, c.name
      from public.companies c
     where auth.uid() is null
        or public.is_company_member(c.id)
     order by c.name
  loop
    for v_row in
      select * from public._gl_backfill_company_core(v_company.id, p_from)
    loop
      company_id := v_company.id;
      company_name := v_company.name;
      document := v_row.document;
      posted := v_row.posted;
      failed := v_row.failed;
      return next;
    end loop;
  end loop;
end;
$function$;

revoke all on function public._gl_backfill_company_core(uuid, timestamptz)
  from public, anon, authenticated;
revoke all on function public.gl_backfill_all(timestamptz) from public, anon;
grant execute on function public.gl_backfill_all(timestamptz) to authenticated;

do $$
declare v_n int;
begin
  select count(*) into v_n from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'gl_backfill_all';
  if v_n < 1 then
    raise exception 'gl_backfill_all missing';
  end if;
  raise notice 'gl_backfill_all ready';
end $$;

commit;
