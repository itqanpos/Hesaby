-- ============================================================================
-- Migration : 202612060004_sale_payments_atomic_and_cash_on_confirm.sql
-- Purpose   : Two fixes around how a sale's payment legs reach the cash
--             register.
--
-- 1) The payment legs were written by the Flutter client in a second request
--    after the sale row existed. A dropped connection between the two left a
--    sale with paid_amount > 0 and no sale_payments row, so the cash register
--    never saw money that was actually collected.
--    Fix: create_sale_draft() and the new update_sale_draft() take the legs in
--    the same call and write them in the same transaction.
--
-- 2) trg_cash_sale_payment_insert recorded a cash movement for every
--    sale_payments INSERT, whatever the sale's status. A payment recorded on a
--    DRAFT invoice therefore appeared in the cash register before the invoice
--    was confirmed (and stayed there if it never was).
--    Fix: the movement is recorded only for a confirmed sale. A new trigger on
--    sales records the movements at the moment a draft becomes confirmed, so
--    the money lands in the register exactly once and exactly when the
--    invoice counts.
--
-- Safe to run on the current database: the 10-argument create_sale_draft()
-- keeps working, because p_payments has a default. The Flutter app also keeps
-- working before this migration runs (it falls back to the old two-step
-- write).
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Link a cash movement to the payment leg that produced it
-- ----------------------------------------------------------------------------
-- The link is the idempotency key: one movement per payment leg, no matter
-- how many times the generator is reached (insert trigger, confirm trigger, or
-- a repair run).

alter table public.cash_transactions
  add column if not exists sale_payment_id uuid
    references public.sale_payments (id) on delete set null;

comment on column public.cash_transactions.sale_payment_id is
  'The sale_payments row this movement was recorded for. NULL for movements
   created before this column existed and for non-sale movements.';

-- NULLs do not collide in a plain unique index, so historical rows are fine.
create unique index if not exists uniq_cash_transactions_sale_payment
  on public.cash_transactions (sale_payment_id);


-- ----------------------------------------------------------------------------
-- 2) One place that turns a payment leg into a cash movement
-- ----------------------------------------------------------------------------

create or replace function public.cash_record_sale_payment(
  p_company_id      uuid,
  p_sale_id         uuid,
  p_sale_payment_id uuid,
  p_amount          numeric,
  p_method          text,
  p_created_by      uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_type          text;
  v_account_id    uuid;
  v_category_id   uuid;
  v_category_name text;
begin
  -- Already recorded for this leg: nothing to do.
  if exists (
    select 1 from public.cash_transactions
     where sale_payment_id = p_sale_payment_id
  ) then
    return;
  end if;

  v_type := public.cash_method_to_account_type(p_method);

  v_account_id := public.cash_default_account_id(p_company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(p_company_id, 'cash');
  end if;
  if v_account_id is null then
    -- No cash account at all — skip silently, exactly as the old trigger did.
    return;
  end if;

  v_category_name := case
    when v_type = 'cash' then 'بيع نقدي'
    else 'بيع بطاقة'
  end;
  v_category_id := public.cash_category_id(p_company_id, v_category_name);

  insert into public.cash_transactions (
    company_id,
    account_id,
    category_id,
    direction,
    amount,
    source_type,
    source_id,
    reference,
    recorded_by,
    sale_payment_id
  ) values (
    p_company_id,
    v_account_id,
    v_category_id,
    'in',
    p_amount,
    'sale',
    p_sale_id,
    'دفعة من بيع',
    coalesce(p_created_by, auth.uid()),
    p_sale_payment_id
  );
end;
$$;

comment on function public.cash_record_sale_payment(uuid, uuid, uuid, numeric, text, uuid) is
  'Records the cash-in movement for one sale_payments row. Idempotent per leg.';

revoke all on function public.cash_record_sale_payment(uuid, uuid, uuid, numeric, text, uuid)
  from anon, public;


-- ----------------------------------------------------------------------------
-- 3) Payment leg inserted → cash movement only when the sale is confirmed
-- ----------------------------------------------------------------------------

create or replace function public.trg_cash_from_sale_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_status text;
begin
  select status into v_status
    from public.sales
   where id = new.sale_id;

  -- A payment recorded on a draft waits for the confirmation. The trigger in
  -- section 4 records it then.
  if v_status is distinct from 'confirmed' then
    return new;
  end if;

  perform public.cash_record_sale_payment(
    new.company_id, new.sale_id, new.id, new.amount, new.payment_method,
    new.created_by
  );

  return new;
end;
$$;

comment on function public.trg_cash_from_sale_payment() is
  'Records a cash-in movement for a sale payment leg, but only once its sale is
   confirmed.';

drop trigger if exists trg_cash_sale_payment_insert on public.sale_payments;
create trigger trg_cash_sale_payment_insert
after insert on public.sale_payments
for each row
execute function public.trg_cash_from_sale_payment();


-- ----------------------------------------------------------------------------
-- 4) Draft → confirmed: record every leg that was waiting
-- ----------------------------------------------------------------------------

create or replace function public.trg_cash_on_sale_confirm()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_leg     record;
  v_legs    int := 0;
begin
  for v_leg in
    select id, company_id, sale_id, amount, payment_method, created_by
      from public.sale_payments
     where sale_id = new.id
     order by created_at, id
  loop
    perform public.cash_record_sale_payment(
      v_leg.company_id, v_leg.sale_id, v_leg.id, v_leg.amount,
      v_leg.payment_method, v_leg.created_by
    );
    v_legs := v_legs + 1;
  end loop;

  -- No legs at all but money on the invoice: the invoice was paid before the
  -- legs existed (an older client, or a draft edited outside the app). Record
  -- it as one cash leg, the same default the repair migration uses. The insert
  -- fires the trigger in section 3, which sees a confirmed sale and records
  -- the movement.
  if v_legs = 0 and new.paid_amount > 0 then
    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, notes, created_by
    ) values (
      new.company_id,
      new.id,
      new.paid_amount,
      'cash',
      'دفعة مسجلة عند تأكيد الفاتورة (بدون تفاصيل طريقة الدفع)',
      new.created_by
    );
  end if;

  return null;
end;
$$;

comment on function public.trg_cash_on_sale_confirm() is
  'Records the cash movements of a sale payment leg at the moment its sale is
   confirmed.';

drop trigger if exists trg_cash_sale_confirm on public.sales;
create trigger trg_cash_sale_confirm
after update on public.sales
for each row
when (old.status = 'draft' and new.status = 'confirmed')
execute function public.trg_cash_on_sale_confirm();


-- ----------------------------------------------------------------------------
-- 5) create_sale_draft(): header + items + payment legs in one transaction
-- ----------------------------------------------------------------------------

-- The old signature cannot gain a parameter through CREATE OR REPLACE, so the
-- old function is dropped and the new one gives p_payments a default: callers
-- that still send the old ten arguments keep working.
drop function if exists public.create_sale_draft(
  uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb
);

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
  p_items          jsonb,
  p_payments       jsonb default '[]'::jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_sale_id uuid;
  v_item    jsonb;
  v_pay     jsonb;
  v_qty     numeric(15,4);
  v_price   numeric(15,4);
  v_leg     numeric(15,4);
  v_sum     numeric(15,4) := 0;
  v_paid    numeric(15,4);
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

  -- Payment legs, in the same transaction as the invoice they belong to.
  -- The cash movement waits for the confirmation (section 4).
  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    -- sale_payments rejects amount <= 0; a zero leg means "nothing paid".
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid()
    );

    v_sum := v_sum + v_leg;
  end loop;

  -- With legs, the money that moved is their sum. Without legs, the caller's
  -- paid amount is all there is (paid_amount <= total needs the item total
  -- first, so this update comes last).
  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  return v_sale_id;
end;
$$;

comment on function public.create_sale_draft(uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb) is
  'Creates a draft sale with its items and payment legs in one transaction.';

revoke all on function public.create_sale_draft(
  uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb
) from anon, public;
grant execute on function public.create_sale_draft(
  uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb
) to authenticated;


-- ----------------------------------------------------------------------------
-- 6) update_sale_draft(): the same, for an existing draft
-- ----------------------------------------------------------------------------
-- Editing a draft used to be four separate client requests, and the payment
-- legs were never rewritten: a draft edited after its first save could keep
-- legs that no longer matched paid_amount.

create or replace function public.update_sale_draft(
  p_sale_id        uuid,
  p_company_id     uuid,
  p_branch_id      uuid,
  p_customer_id    uuid,
  p_sale_date      timestamptz,
  p_discount       numeric,
  p_tax_amount     numeric,
  p_paid_amount    numeric,
  p_invoice_number text,
  p_notes          text,
  p_items          jsonb,
  p_payments       jsonb default '[]'::jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_status text;
  v_item   jsonb;
  v_pay    jsonb;
  v_qty    numeric(15,4);
  v_price  numeric(15,4);
  v_leg    numeric(15,4);
  v_sum    numeric(15,4) := 0;
  v_paid   numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  select status into v_status
    from public.sales
   where id = p_sale_id;

  if v_status is null then
    raise exception 'Sale % not found', p_sale_id using errcode = 'P0002';
  end if;
  if v_status <> 'draft' then
    raise exception 'Only a draft sale can be edited (sale % is %)',
      p_sale_id, v_status
      using errcode = 'check_violation';
  end if;

  -- paid_amount, discount and tax_amount go to zero first. The total is
  -- recomputed from the item rows on every statement, and while the items are
  -- being rewritten the subtotal passes through zero: a discount left in place
  -- would make the total negative and fail sales_total_non_negative.
  update public.sales
     set branch_id      = p_branch_id,
         customer_id    = p_customer_id,
         sale_date      = coalesce(p_sale_date, sale_date),
         discount       = 0,
         tax_amount     = 0,
         paid_amount    = 0,
         invoice_number = nullif(btrim(coalesce(p_invoice_number, '')), ''),
         notes          = nullif(btrim(coalesce(p_notes, '')), '')
   where id = p_sale_id;

  delete from public.sale_items where sale_id = p_sale_id;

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
      p_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- The discount and the tax come back now that the subtotal is correct.
  update public.sales
     set discount   = coalesce(p_discount, 0),
         tax_amount = coalesce(p_tax_amount, 0)
   where id = p_sale_id;

  -- The legs are rewritten, not appended: the draft has not been confirmed, so
  -- none of them produced a cash movement yet.
  delete from public.sale_payments where sale_id = p_sale_id;

  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by
    )
    values (
      p_company_id,
      p_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid()
    );

    v_sum := v_sum + v_leg;
  end loop;

  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = p_sale_id;
  end if;

  return p_sale_id;
end;
$$;

comment on function public.update_sale_draft(uuid, uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb) is
  'Rewrites a draft sale with its items and payment legs in one transaction.';

revoke all on function public.update_sale_draft(
  uuid, uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb
) from anon, public;
grant execute on function public.update_sale_draft(
  uuid, uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb
) to authenticated;


-- ----------------------------------------------------------------------------
-- 7) create_offline_sale(): write the legs before the confirmation
-- ----------------------------------------------------------------------------
-- The old body confirmed the sale first and inserted the payment leg after,
-- which under the new trigger would leave the movement to the insert trigger
-- instead of the confirmation. Same result, but one path is easier to reason
-- about: legs first, then confirm, and the confirmation records them.

create or replace function public.create_offline_sale(
  p_company_id uuid,
  p_client_uuid uuid,
  p_payload jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_existing uuid;
  v_sale_id uuid;
  v_subtotal numeric(15,4) := 0;
  v_discount numeric(15,4);
  v_tax numeric(15,4);
  v_paid numeric(15,4);
  v_total numeric(15,4);
  v_payment_status text;
  v_payment_method text;
  v_item jsonb;
  v_pay jsonb;
  v_leg numeric(15,4);
  v_qty numeric(15,4);
  v_price numeric(15,4);
begin
  -- Membership check.
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
  ) then
    raise exception 'Permission denied: not a member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- Idempotency.
  select id into v_existing
  from public.sales
  where company_id = p_company_id
    and client_uuid = p_client_uuid
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- Extract header values.
  v_discount := coalesce((p_payload->>'discount')::numeric, 0);
  v_tax      := coalesce((p_payload->>'tax_amount')::numeric, 0);
  v_paid     := coalesce((p_payload->>'paid_amount')::numeric, 0);
  v_payment_method := nullif(p_payload->>'payment_method', '');

  -- Compute subtotal.
  for v_item in
    select * from jsonb_array_elements(
      coalesce(p_payload->'items', '[]'::jsonb)
    )
  loop
    v_qty   := coalesce((v_item->>'quantity')::numeric, 0);
    v_price := coalesce((v_item->>'unit_price')::numeric, 0);
    v_subtotal := v_subtotal + (v_qty * v_price);
  end loop;

  v_total := v_subtotal - v_discount + v_tax;

  if v_paid <= 0 then
    v_payment_status := 'unpaid';
  elsif v_paid >= v_total then
    v_payment_status := 'paid';
  else
    v_payment_status := 'partial';
  end if;

  -- Insert sale as draft (client_uuid marks it as offline-origin).
  insert into public.sales (
    company_id, branch_id, customer_id, sale_date, status,
    subtotal, discount, tax_amount, total, paid_amount,
    payment_status, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    (p_payload->>'branch_id')::uuid,
    nullif(p_payload->>'customer_id', '')::uuid,
    coalesce((p_payload->>'sale_date')::timestamptz, now()),
    'draft',
    v_subtotal, v_discount, v_tax, v_total, v_paid,
    v_payment_status,
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  -- Insert items.
  for v_item in
    select * from jsonb_array_elements(
      coalesce(p_payload->'items', '[]'::jsonb)
    )
  loop
    v_qty   := coalesce((v_item->>'quantity')::numeric, 0);
    v_price := coalesce((v_item->>'unit_price')::numeric, 0);

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty, v_price, (v_qty * v_price),
      nullif(v_item->>'notes', '')
    );
  end loop;

  -- Payment legs, still on the draft: the confirmation below records them.
  for v_pay in
    select * from jsonb_array_elements(
      coalesce(p_payload->'payments', '[]'::jsonb)
    )
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      coalesce(nullif(v_pay->>'payment_method', ''), 'cash'),
      auth.uid()
    );
  end loop;

  if v_paid > 0 and v_payment_method is not null
     and jsonb_array_length(coalesce(p_payload->'payments', '[]'::jsonb)) = 0 then
    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_paid,
      v_payment_method,
      auth.uid()
    );
  end if;

  -- Confirm — fires stock, cash, and customer-balance triggers.
  update public.sales
  set status = 'confirmed',
      confirmed_at = now()
  where id = v_sale_id;

  return v_sale_id;
end;
$$;

grant execute on function public.create_offline_sale(
  uuid, uuid, jsonb
) to authenticated;


-- ============================================================================
-- End of migration
-- ============================================================================
