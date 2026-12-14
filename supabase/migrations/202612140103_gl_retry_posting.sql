-- ============================================================================
-- Migration : 202612140103_gl_retry_posting.sql
-- Purpose   : Retry a document whose posting failed, from the app.
--
-- Since 073 a posting failure never blocks a document: it is recorded in
-- gl_posting_errors and the document goes through. This is the other half:
-- the accounting screen lists those rows and the user retries them once the
-- cause is fixed. A retry that succeeds clears the error rows for that
-- document, because the document now has its entry.
--
-- The app reads gl_posting_errors directly (select is granted to members);
-- only the retry needs a function, because it has to pick the right writer.
--
-- Safe to run more than once.
-- ============================================================================

begin;


-- Does this document carry anything to post? A zero-amount row, or a document
-- that is not confirmed, has nothing to send to the journal.
create or replace function public.gl_document_has_value(
  p_source_type text,
  p_source_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_amount numeric;
begin
  if p_source_id is null then
    return false;
  end if;

  case p_source_type
    when 'sale' then
      select total into v_amount from public.sales where id = p_source_id;
    when 'sale_return' then
      select total into v_amount from public.sale_returns where id = p_source_id;
    when 'purchase' then
      select total into v_amount from public.purchases where id = p_source_id;
    when 'purchase_return' then
      select total into v_amount from public.purchase_returns where id = p_source_id;
    when 'expense' then
      select amount into v_amount from public.expenses where id = p_source_id;
    when 'customer_payment' then
      select amount into v_amount from public.customer_payments where id = p_source_id;
    when 'supplier_payment' then
      select amount into v_amount from public.supplier_payments where id = p_source_id;
    when 'payroll', 'payroll_payment' then
      select net_amount into v_amount from public.employee_salaries where id = p_source_id;
    else
      return true;
  end case;

  return coalesce(v_amount, 0) > 0;
end;
$function$;

create or replace function public.gl_retry_posting(
  p_company_id uuid,
  p_source_type text,
  p_source_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_entry uuid;
begin
  -- العضوية لوحدها مش كفاية: الدالة بترحّل قيود في اليومية. نفس نمط 078:
  -- الشرط القديم **و** has_permission (deny-list، فمفيش توسيع لأي حد).
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;
  if p_source_id is null then
    raise exception 'A retry needs the document id' using errcode = '22023';
  end if;

  case p_source_type
    when 'sale' then
      v_entry := public.gl_post_sale(p_source_id);
    when 'sale_return' then
      v_entry := public.gl_post_sale_return(p_source_id);
    when 'purchase' then
      v_entry := public.gl_post_purchase(p_source_id);
    when 'purchase_return' then
      v_entry := public.gl_post_purchase_return(p_source_id);
    when 'expense' then
      v_entry := public.gl_post_expense(p_source_id);
    when 'customer_payment' then
      v_entry := public.gl_post_customer_payment(p_source_id);
    when 'supplier_payment' then
      v_entry := public.gl_post_supplier_payment(p_source_id);
    when 'payroll' then
      v_entry := public.gl_post_payroll_accrual(p_source_id);
      if v_entry is null and public.gl_post_salary(p_source_id) is not null then
        select id into v_entry
          from public.gl_journal_entries
         where company_id = p_company_id
           and source_type = 'payroll_payment'
           and source_id = p_source_id
           and reversal_of is null
         limit 1;
      end if;
    when 'payroll_payment' then
      v_entry := public.gl_post_salary(p_source_id);
    else
      raise exception 'Unknown document type %', p_source_type
        using errcode = '22023';
  end case;

  -- No entry came back. Before calling that a failure, check the two cases
  -- where nothing needs posting at all:
  --   * the document already has an entry (a salary paid by the old rule has
  --     one under 'payroll', which is why the new writers return null);
  --   * the document carries no amount.
  if v_entry is null then
    select id into v_entry
      from public.gl_journal_entries
     where company_id = p_company_id
       and source_id = p_source_id
       and reversal_of is null
     order by entry_no
     limit 1;
  end if;

  if v_entry is null and not public.gl_document_has_value(p_source_type, p_source_id) then
    delete from public.gl_posting_errors
     where company_id = p_company_id and source_id = p_source_id;
    return null;
  end if;

  if v_entry is null then
    raise exception 'The document still cannot be posted; the reason is unchanged.'
      using errcode = '23514';
  end if;

  delete from public.gl_posting_errors
   where company_id = p_company_id
     and source_id = p_source_id
     and source_type in (p_source_type, 'payroll', 'payroll_payment');

  return v_entry;
end;
$function$;

revoke all on function public.gl_document_has_value(text, uuid)
  from public, anon, authenticated;
-- إعادة المنح بعد الـcreate or replace (تريجر 075 بيسحب EXECUTE من public).
revoke all on function public.gl_retry_posting(uuid, text, uuid) from public, anon;
grant execute on function public.gl_retry_posting(uuid, text, uuid) to authenticated;

do $$
declare v_n int;
begin
  select count(*) into v_n from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'gl_retry_posting';
  if v_n <> 1 then
    raise exception 'retry functions missing';
  end if;
  raise notice 'retry function ready';
end $$;

notify pgrst, 'reload schema';

commit;
