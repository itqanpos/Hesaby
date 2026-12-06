-- Atomic creation of a draft sale (header + items + paid amount).
--
-- Before: the Flutter client inserted the sale, then its items, then
-- updated paid_amount as three separate requests. A dropped connection
-- in the middle left an incomplete draft behind.
--
-- Now: one RPC. A plpgsql function runs in a single transaction, so any
-- error rolls back everything.
--
-- SECURITY INVOKER on purpose: the existing RLS policies
-- (sales_insert_company_staff, sale_items policies) and triggers apply
-- exactly as they did for the direct client inserts. No new privileges.
--
-- Order matches the old client flow: header with paid_amount = 0, then
-- items (trg_sale_items_recompute_totals refreshes subtotal/total), then
-- paid_amount (constraint paid_amount <= total needs the total first).

create or replace function public.create_sale_draft(
  p_company_id     uuid,
  p_branch_id      uuid,
  p_customer_id    uuid,
  p_sale_date      timestamptz,
  p_discount       numeric,
  p_tax_amount     numeric,
  p_paid_amount    numeric,
  p_invoice_number text,
  p_notes          text,
  p_items          jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_sale_id uuid;
  v_item    jsonb;
  v_qty     numeric(15,4);
  v_price   numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.sales (
    company_id, branch_id, customer_id, sale_date,
    discount, tax_amount, paid_amount,
    invoice_number, notes, created_by
  )
  values (
    p_company_id,
    p_branch_id,
    p_customer_id,
    coalesce(p_sale_date, now()),
    coalesce(p_discount, 0),
    coalesce(p_tax_amount, 0),
    0,
    nullif(btrim(coalesce(p_invoice_number, '')), ''),
    nullif(btrim(coalesce(p_notes, '')), ''),
    auth.uid()
  )
  returning id into v_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  if coalesce(p_paid_amount, 0) > 0 then
    update public.sales
       set paid_amount = p_paid_amount
     where id = v_sale_id;
  end if;

  return v_sale_id;
end;
$$;

revoke all on function public.create_sale_draft(
  uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb
) from anon, public;
grant execute on function public.create_sale_draft(
  uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb
) to authenticated;
