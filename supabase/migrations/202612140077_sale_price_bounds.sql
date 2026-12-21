-- ============================================================================
-- Migration : 202612140077_sale_price_bounds.sql
-- الحالة     : اتنفذت على الإنتاج 2026-12-14. الملف مسجّل هنا كمرجع مطابق
--               للّي اتنفذ بالحرف؛ مش محتاج تشغيل تاني.
-- Purpose   : بند (7) من مراجعة الأمان — سعر بند البيع بيتحقق على السيرفر.
--
-- نسخة 3 (14 ديسمبر، بعد رفض الـCTO للنسخة 2):
--   * `create_offline_sale` (نسخة الـpayload) اتبنت **من جسم الإنتاج الطازة**
--     (تفريغ 14 ديسمبر) بالحرف، واتزادت عليها الفحوصات بس: العضوية النشطة،
--     الفرع/العميل من نفس الشركة، البنود مش فاضية، كمية > 0، وحدة موجودة،
--     الصنف من الشركة، `assert_sale_item_price`، وحدود الخصم/الضريبة/المدفوع.
--     **لوب المدفوعات والـfallback والتأكيد زي الإنتاج بالحرف** — النسخة
--     اللي قبلها كانت بتستبدلهم برجل دفع واحدة، والدفع المقسوم (نقدي +
--     بطاقة) كان بيروح، وده مسار المندوب الأساسي.
--   * `create_sale_draft` اتشالت من الملف: تعريفها الوحيد في 080 المدموج.
--   * `update_sale_draft` = جسم الإنتاج + فحص `unit_id` + نداء
--     `assert_sale_item_price` (نفس اللي الـCTO قبله).
--   * كل `grant execute` بقت `to authenticated, service_role`.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1) فحص سعر بند واحد — مكان واحد للقاعدة كلها
-- ----------------------------------------------------------------------------

create or replace function public.assert_sale_item_price(
  p_company_id uuid,
  p_product_id uuid,
  p_unit_id    uuid,
  p_price      numeric
)
returns void
language plpgsql
stable
set search_path = public
as $$
declare
  v_min numeric;
  v_max numeric;
begin
  if p_product_id is null then
    raise exception 'VALIDATION_FAILED: product_id مفقود في أحد العناصر'
      using errcode = 'P0001';
  end if;

  if p_price is null then
    raise exception 'VALIDATION_FAILED: سعر الوحدة مفقود (product=%)', p_product_id
      using errcode = 'P0001';
  end if;

  if p_price < 0 then
    raise exception 'VALIDATION_FAILED: سعر الوحدة لا يمكن أن يكون سالبًا (product=%)', p_product_id
      using errcode = 'P0001';
  end if;

  -- الوحدة اختيارية: بعض المسارات مابتبعتش unit_id، وساعتها بنستخدم حدود
  -- المنتج بس.
  select coalesce(pu.min_selling_price, p.min_selling_price),
         coalesce(pu.max_selling_price, p.max_selling_price)
    into v_min, v_max
    from public.products p
    left join public.product_units pu
      on pu.product_id = p.id
     and pu.company_id = p.company_id
     and p_unit_id is not null
     and pu.unit_id = p_unit_id
   where p.id = p_product_id
     and p.company_id = p_company_id
   limit 1;

  if v_min is null and v_max is null then
    if p_price <= 0 then
      raise exception 'VALIDATION_FAILED: سعر الوحدة لازم يكون أكبر من صفر (product=%)', p_product_id
        using errcode = 'P0001';
    end if;
    return;
  end if;

  if (v_min is not null and p_price < v_min)
     or (v_max is not null and p_price > v_max) then
    raise exception 'VALIDATION_FAILED: سعر الوحدة % خارج الحدود %..% (product=%)',
      p_price, coalesce(v_min::text, '-'), coalesce(v_max::text, '+'), p_product_id
      using errcode = 'P0001';
  end if;
end;
$$;

comment on function public.assert_sale_item_price(uuid, uuid, uuid, numeric) is
  'Checks one sale line price against the product/unit min_selling_price and max_selling_price. With no bounds the price must be above zero. The single place the price rule lives.';

revoke all on function public.assert_sale_item_price(uuid, uuid, uuid, numeric) from anon, public;
grant execute on function public.assert_sale_item_price(uuid, uuid, uuid, numeric) to authenticated;

-- ----------------------------------------------------------------------------
-- 2) create_offline_sale (نسخة الـpayload) — جسم الإنتاج + الفحوصات
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.create_offline_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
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
  v_branch_id uuid;
  v_customer_id uuid;
  v_product_id uuid;
  v_unit_id uuid;
begin
  -- Membership check.
  if not exists (
    select 1 from public.company_members cm
     where cm.company_id = p_company_id
       and cm.user_id = auth.uid()
       and cm.is_active = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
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

  -- الفرع والعميل لازم يكونوا من نفس الشركة.
  v_branch_id := nullif(p_payload->>'branch_id', '')::uuid;
  if v_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.branches b
     where b.id = v_branch_id and b.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = 'P0001';
  end if;

  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  if v_customer_id is not null and not exists (
    select 1 from public.customers c
     where c.id = v_customer_id and c.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: العميل لا ينتمي للشركة' using errcode = 'P0001';
  end if;

  -- Extract header values.
  v_discount := coalesce((p_payload->>'discount')::numeric, 0);
  v_tax      := coalesce((p_payload->>'tax_amount')::numeric, 0);
  v_paid     := coalesce((p_payload->>'paid_amount')::numeric, 0);
  v_payment_method := nullif(p_payload->>'payment_method', '');

  -- البنود: مش فاضية، كمية > 0، الصنف والوحدة من الشركة، والسعر جوه الحدود.
  if p_payload->'items' is null
     or jsonb_typeof(p_payload->'items') <> 'array'
     or jsonb_array_length(p_payload->'items') = 0 then
    raise exception 'VALIDATION_FAILED: قائمة العناصر فارغة' using errcode = 'P0001';
  end if;

  for v_item in
    select * from jsonb_array_elements(p_payload->'items')
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_unit_id    := nullif(v_item->>'unit_id', '')::uuid;
    v_qty        := nullif(v_item->>'quantity', '')::numeric;
    v_price      := nullif(v_item->>'unit_price', '')::numeric;

    if v_qty is null or v_qty <= 0 then
      raise exception 'VALIDATION_FAILED: الكمية يجب أن تكون أكبر من صفر (product=%)', v_product_id
        using errcode = 'P0001';
    end if;

    if v_unit_id is null then
      raise exception 'VALIDATION_FAILED: unit_id مطلوب في كل بند (product=%)', v_product_id
        using errcode = 'P0001';
    end if;

    if not exists (
      select 1 from public.products p
       where p.id = v_product_id and p.company_id = p_company_id
    ) then
      raise exception 'VALIDATION_FAILED: المنتج % لا ينتمي للشركة', v_product_id
        using errcode = 'P0001';
    end if;

    perform public.assert_sale_item_price(
      p_company_id, v_product_id, v_unit_id, v_price
    );

    v_subtotal := v_subtotal + (v_qty * v_price);
  end loop;

  if v_discount < 0 or v_discount > v_subtotal then
    raise exception 'VALIDATION_FAILED: الخصم % خارج 0..%', v_discount, v_subtotal
      using errcode = 'P0001';
  end if;

  if v_tax < 0 then
    raise exception 'VALIDATION_FAILED: الضريبة لا يمكن أن تكون سالبة' using errcode = 'P0001';
  end if;

  if v_paid < 0 then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع لا يمكن أن يكون سالبًا' using errcode = 'P0001';
  end if;

  v_total := v_subtotal - v_discount + v_tax;

  if v_total < 0 then
    raise exception 'VALIDATION_FAILED: الإجمالي بعد الخصم سالب' using errcode = 'P0001';
  end if;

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
    v_branch_id,
    v_customer_id,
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
      v_product_id,
      v_unit_id,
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
$function$;
comment on function public.create_offline_sale(uuid, uuid, jsonb) is
  'Creates an offline-origin sale from a client payload: active membership, branch/customer in the same company, non-empty items, positive quantities, unit required, prices inside the product/unit bounds, discount/tax/paid bounds. Draft, payment legs, then confirm — the production flow, unchanged.';

revoke all on function public.create_offline_sale(uuid, uuid, jsonb) from anon, public;
grant execute on function public.create_offline_sale(uuid, uuid, jsonb) to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 3) create_offline_sale — نسخة التسعة بارامتر: دالة ميتة، بتتشال
--
-- الـdry-run أثبت إنها مكسورة على الإنتاج أصلًا: بتقرا من `public.members`
-- والجدول مش موجود، وكمان مابتدخلش `unit_id` في `sale_items` مع إن العمود
-- NOT NULL. محدش بيناديها: التطبيقين بينادوا نسخة الـpayload.
-- ----------------------------------------------------------------------------

drop function if exists public.create_offline_sale(
  uuid, uuid, uuid, jsonb, text, numeric, numeric, text, uuid
);

-- ----------------------------------------------------------------------------
-- 4) update_sale_draft — جسم الإنتاج + فحص الوحدة + فحص السعر
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.update_sale_draft(p_sale_id uuid, p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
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

    if nullif(v_item->>'unit_id', '') is null then
      raise exception 'VALIDATION_FAILED: unit_id مطلوب في كل بند (product=%)',
        v_item->>'product_id'
        using errcode = 'P0001';
    end if;

    -- حدود السعر للصنف (بند 7): نفس قاعدة شاشة البيع.
    perform public.assert_sale_item_price(
      p_company_id,
      (v_item->>'product_id')::uuid,
      nullif(v_item->>'unit_id', '')::uuid,
      v_price
    );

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
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      p_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid(),
      -- The shift the client says the money belongs to. The guard on
      -- cash_transactions checks it before it is used.
      nullif(btrim(coalesce(v_pay->>'shift_id', '')), '')::uuid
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
$function$;

revoke all on function public.update_sale_draft(uuid, uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb) from anon, public;
grant execute on function public.update_sale_draft(uuid, uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb) to authenticated, service_role;

commit;
