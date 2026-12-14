-- ============================================================================
-- Migration : 202612140082_gl_backfill_all_documents.sql
-- Purpose   : One backfill entry point per company, covering every document
--             type, so a company can be brought into the journal with a single
--             call and nothing else has to be remembered.
--
-- Nothing here runs by itself. This is the function someone calls, per
-- company, when they decide that company's history should be posted.
--
-- What it posts
--   sales, sale returns, purchases, purchase returns, expenses, customer
--   payments, supplier payments, salaries (the month's accrual and, when the
--   salary was already paid, its settlement).
--
-- What it never does
--   * It never posts a document twice: every writer is idempotent on the
--     document, so a second run posts nothing new.
--   * It never touches a salary that the old rule already expensed and paid:
--     that salary's entry is reused and its settlement is skipped.
--   * It never deletes or edits an existing entry.
--
-- Safe to run more than once.
-- ============================================================================

begin;

create or replace function public.gl_backfill_company_documents(
  p_company_id uuid,
  p_from timestamptz default null
)
returns table (document text, posted int, failed int)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_row record;
  v_any boolean := false;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  if not public.gl_ready(p_company_id) then
    raise exception 'Company % has no chart of accounts', p_company_id
      using errcode = '22023';
  end if;

  for v_row in
    select * from public._gl_backfill_company_core(p_company_id, p_from)
  loop
    v_any := true;
    document := v_row.document;
    posted := v_row.posted;
    failed := v_row.failed;
    return next;
  end loop;

  for v_row in
    select * from public.gl_backfill_purchase_returns(p_company_id, p_from)
  loop
    v_any := true;
    document := 'purchase_returns';
    posted := v_row.posted;
    failed := v_row.failed;
    return next;
  end loop;

  for v_row in
    select * from public._gl_backfill_payroll(p_company_id, p_from)
  loop
    v_any := true;
    document := 'payroll_accrual';
    posted := v_row.posted;
    failed := v_row.failed;
    return next;
  end loop;

  if not v_any then
    return;
  end if;
end;
$function$;

-- Every company at once, for whoever wants that. From the SQL Editor (no
-- signed-in user) it covers all companies; from the app it covers the
-- companies the caller belongs to.
create or replace function public.gl_backfill_all_documents(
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
     where (auth.uid() is null or public.is_company_member(c.id))
       and public.gl_ready(c.id)
     order by c.name
  loop
    for v_row in
      select * from public.gl_backfill_company_documents(v_company.id, p_from)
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

revoke all on function public.gl_backfill_company_documents(uuid, timestamptz)
  from public, anon;
grant execute on function public.gl_backfill_company_documents(uuid, timestamptz)
  to authenticated;
revoke all on function public.gl_backfill_all_documents(timestamptz) from public, anon;
grant execute on function public.gl_backfill_all_documents(timestamptz) to authenticated;

do $$
declare v_n int;
begin
  select count(*) into v_n from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('gl_backfill_company_documents', 'gl_backfill_all_documents');
  if v_n <> 2 then
    raise exception 'expected 2 backfill functions, found %', v_n;
  end if;
  raise notice 'document backfill ready';
end $$;

commit;
