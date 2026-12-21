-- 202612210022_create_offline_supplier_payment.sql
-- ٣ منطقها مختلف — create_offline_supplier_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.create_offline_supplier_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_supplier_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check -----------------------------------------------
  if not public.has_permission(p_company_id, 'payments.record') then
    raise exception 'Permission denied: % lacks payments.record',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.supplier_payments
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_supplier_id := nullif(p_payload->>'supplier_id', '')::uuid;

  if v_supplier_id is null then
    raise exception 'supplier_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.suppliers
     where id = v_supplier_id
       and company_id = p_company_id
  ) then
    raise exception 'Supplier % not found in company %',
      v_supplier_id, p_company_id
      using errcode = '23503';
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.supplier_payments (
    company_id, supplier_id, amount, method, reference, notes,
    created_by, client_uuid
  )
  values (
    p_company_id,
    v_supplier_id,
    v_amount,
    v_method,
    nullif(p_payload->>'reference', ''),
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$;

-- md5(prosrc) على الحي: 986bfdae92d39099f4bef4df42839113
