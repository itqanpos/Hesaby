-- ============================================================================
-- Migration : 202612140080_sale_draft_client_uuid.sql
-- Purpose   : `create_sale_draft` تبقى idempotent بـ`client_uuid`.
--
-- المشكلة: الدالة كانت بتكتب صف جديد كل مرة، ومابتسجّلش `client_uuid`، فإعادة
-- نفس الحفظ (نت ضاع، دبل-تاب، retry من الطابور) بتعمل فاتورة تانية بنفس
-- المحتوى — وده اللي طلع صفين مسودة متطابقين على شركة الاختبار.
--
-- التغيير: بارامتر جديد `p_client_uuid uuid DEFAULT NULL` (اختياري، فالتوافق
-- الخلفي محفوظ)، ولو موجود: الأول بندوّر على فاتورة بنفس الـuuid ونرجّعها،
-- وبعدين بنكتبه على الصف. باقي الدالة زي ما هي بالحرف (نفس تدفّق draft،
-- ونفس كتابة البنود وأرجل الدفع).
--
-- `paid_amount` ما اتلمستش: الدالة بتدخل 0 وبعدين بتحدّثه لو `v_paid > 0`،
-- وده سلوك صحيح — مش باج.
-- ============================================================================

begin;

-- ============================================================
-- create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb) RETURNS uuid
-- ============================================================
CREATE OR REPLACE FUNCTION public.create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb DEFAULT '[]'::jsonb, p_client_uuid uuid DEFAULT NULL)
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

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  return v_sale_id;
end;
$function$


-- ============================================================

comment on function public.create_sale_draft(uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb, uuid) is
  'Creates a draft sale with its items and payment legs in one transaction. Idempotent on p_client_uuid: a repeated save returns the existing invoice instead of writing a second one.';

revoke all on function public.create_sale_draft(uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb, uuid) from anon, public;
grant execute on function public.create_sale_draft(uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb, uuid) to authenticated;

-- النسخة القديمة (11 بارامتر) بتتشال عشان ما يبقاش فيه نسختين بنفس الاسم
-- والعميل القديم يختار أي واحدة.
drop function if exists public.create_sale_draft(
  uuid, uuid, uuid, timestamptz, numeric, numeric, numeric, text, text, jsonb, jsonb
);

commit;
