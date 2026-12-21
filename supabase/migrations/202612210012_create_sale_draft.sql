-- 202612210012_create_sale_draft.sql
-- ٢ توقيعها اتغيّر — create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb, p_client_uuid uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

-- التوقيع القديم اللي في الريبو مش موجود على الحي. لازم يتشال الأول،
-- وإلا هيفضل overload قديم شغال جنب الجديد.
drop function if exists public.create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb DEFAULT '[]'::jsonb);

CREATE OR REPLACE FUNCTION public.create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb, p_client_uuid uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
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

  -- Idempotency: the same save retried (network drop, double tap) must not
  -- write a second invoice. `client_uuid` comes from the caller and is unique
  -- per save attempt.
  if p_client_uuid is not null then
    select s.id into v_sale_id
      from public.sales s
     where s.company_id = p_company_id
       and s.client_uuid = p_client_uuid
     limit 1;

    if v_sale_id is not null then
      return v_sale_id;
    end if;
  end if;

  insert into public.sales (
    company_id, branch_id, customer_id, sale_date,
    discount, tax_amount, paid_amount,
    invoice_number, notes, created_by, client_uuid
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
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    -- حدود السعر للصنف (بند 7 من مراجعة الأمان): نفس قاعدة شاشة البيع،
    -- وبتتنفّذ في نفس مكان `create_sale_draft` القديمة — قبل كتابة البند.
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
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      v_sale_id,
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

  -- With legs, the money that moved is their sum. Without legs, the caller's
  -- paid amount is all there is (paid_amount <= total needs the item total
  -- first, so this update comes last).
  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  -- منع البيع الآجل (إعداد الشركة allow_credit_sale): الباقي على العميل
  -- ممنوع لما الإعداد مقفول. الفحص هنا — بعد إدخال البنود وضبط الخصم
  -- والضريبة، لأن الإجمالي بيتحسب منهم — وقبل أي كتابة على paid_amount.
  -- الفحص في السيرفر مش في الواجهة، فأي عميل قديم أو نداء مباشر بيخضع له.
  if coalesce(v_paid, 0) < coalesce((select s.total from public.sales s where s.id = v_sale_id), 0)
     and not coalesce((select cs.allow_credit_sale
                         from public.company_settings cs
                        where cs.company_id = p_company_id), true)
  then
    raise exception 'البيع الآجل مقفول في إعدادات الشركة'
      using errcode = '42501';
  end if;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  return v_sale_id;
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.create_sale_draft(uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb, uuid) from public, anon;
grant execute on function public.create_sale_draft(uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb, uuid) to authenticated, service_role;

-- md5(prosrc) على الحي: 48002b94f4ca13b74b4ec08ff3699f35
