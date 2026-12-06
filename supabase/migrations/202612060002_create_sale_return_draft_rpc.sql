-- OPTIONAL / separate patch. Atomic creation of a draft sale return
-- (header + items) in one transaction.
--
-- NOTE: the sale_returns / sale_return_items tables are not defined in
-- supabase/migrations in the repo, so the column list below was taken
-- from the client payload in sales_remote_datasource.dart (createReturn).
-- Check it against your live schema before applying.
--
-- SECURITY INVOKER: existing RLS policies and triggers apply unchanged.

create or replace function public.create_sale_return_draft(
  p_company_id    uuid,
  p_branch_id     uuid,
  p_sale_id       uuid,
  p_customer_id   uuid,
  p_return_date   date,
  p_refund_method text,
  p_notes         text,
  p_items         jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_return_id uuid;
  v_item      jsonb;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, customer_id,
    return_date, refund_method, notes, created_by
  )
  values (
    p_company_id, p_branch_id, p_sale_id, p_customer_id,
    p_return_date, p_refund_method,
    nullif(btrim(coalesce(p_notes, '')), ''),
    auth.uid()
  )
  returning id into v_return_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_return_id,
      nullif(v_item->>'sale_item_id', '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_price')::numeric,
      (v_item->>'line_total')::numeric,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  return v_return_id;
end;
$$;

revoke all on function public.create_sale_return_draft(
  uuid, uuid, uuid, uuid, date, text, text, jsonb
) from anon, public;
grant execute on function public.create_sale_return_draft(
  uuid, uuid, uuid, uuid, date, text, text, jsonb
) to authenticated;
