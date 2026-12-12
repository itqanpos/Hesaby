-- ----------------------------------------------------------------------------
-- Credit notes, so the invoices page can show what it is missing.
--
-- «غير محصل على الفواتير» sums max(total - paid, 0) over confirmed invoices.
-- A return refunded to the customer's balance credits the customer but does not
-- reduce what the invoice still shows, so the invoices figure and «مديونية
-- العملاء» differ by exactly the credit notes. On the test company that was
-- 354,595.50 against 354,505.50: 3 returns of 30.00 refunded to balance.
--
-- This function only reports the credit notes. Nothing that already works
-- changes, and no existing number moves until the page decides to use it.
-- ----------------------------------------------------------------------------

create or replace function public.customer_credit_notes_total(
  p_company_id uuid,
  p_branch_id  uuid default null,
  p_from       timestamptz default null,
  p_to         timestamptz default null
)
returns table (
  credit_notes_total numeric,
  credit_notes_count integer
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  select coalesce(sum(r.total), 0)::numeric,
         count(*)::integer
    from public.sale_returns r
   where r.company_id = p_company_id
     and r.status = 'confirmed'
     -- Refunded to the customer's balance, not out of the drawer: that is the
     -- credit note. A cash refund already left through the register.
     and r.refund_method = 'balance'
     and (p_branch_id is null or r.branch_id = p_branch_id)
     and (p_from is null or r.return_date >= p_from::date)
     and (p_to   is null or r.return_date <= p_to::date);
end;
$$;

comment on function public.customer_credit_notes_total(uuid, uuid, timestamptz, timestamptz) is
  'Sum and count of confirmed returns refunded to the customer balance (credit
   notes) in a period. Explains the gap between «غير محصل على الفواتير» and
   «مديونية العملاء».';

revoke all on function public.customer_credit_notes_total(uuid, uuid, timestamptz, timestamptz)
  from public, anon;
grant execute on function public.customer_credit_notes_total(uuid, uuid, timestamptz, timestamptz)
  to authenticated;
