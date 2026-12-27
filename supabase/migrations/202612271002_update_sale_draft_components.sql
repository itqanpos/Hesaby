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
  v_item_id uuid;
  v_comp    jsonb;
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

  -- الفرع لازم يكون تابع لنفس الشركة: التعديل بيكتب branch_id في رأس الفاتورة،
  -- والأرضية بتتحسب من تكلفة الفرع — فقبول فرع غريب بيفتح باب اختيار تكلفة أقل.
  if p_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.branches b
     where b.id = p_branch_id
       and b.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = 'P0001';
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
    perform public.assert_sale_item_price_floor(
      p_company_id,
      (v_item->>'product_id')::uuid,
      nullif(v_item->>'unit_id', '')::uuid,
      v_price,
      p_branch_id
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
    )
    returning id into v_item_id;

    for v_comp in
      select * from jsonb_array_elements(coalesce(v_item->'components', '[]'::jsonb))
    loop
      insert into public.sale_item_components (
        company_id, sale_item_id, component_product_id, unit_id,
        quantity, conversion_factor, unit_cost, unit_price
      )
      values (
        p_company_id,
        v_item_id,
        (v_comp->>'product_id')::uuid,
        (v_comp->>'unit_id')::uuid,
        (v_comp->>'quantity')::numeric,
        public.unit_conversion_factor(
          (v_comp->>'product_id')::uuid,
          nullif(v_comp->>'unit_id', '')::uuid
        ),
        coalesce((
          select coalesce(nullif(ib.average_cost, 0), p.cost_price, 0)
            from public.products p
            left join public.inventory_balances ib
              on ib.product_id = p.id and ib.branch_id = p_branch_id
           where p.id = (v_comp->>'product_id')::uuid
        ), 0),
        coalesce((v_comp->>'unit_price')::numeric, 0)
      )
      on conflict (sale_item_id, component_product_id, unit_id) do nothing;
    end loop;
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

  -- منع البيع الآجل (إعداد الشركة allow_credit_sale): الباقي على العميل
  -- ممنوع لما الإعداد مقفول. الفحص هنا — بعد إدخال البنود وضبط الخصم
  -- والضريبة، لأن الإجمالي بيتحسب منهم — وقبل أي كتابة على paid_amount.
  -- الفحص في السيرفر مش في الواجهة، فأي عميل قديم أو نداء مباشر بيخضع له.
  if coalesce(v_paid, 0) < coalesce((select s.total from public.sales s where s.id = p_sale_id), 0)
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
     where id = p_sale_id;
  end if;

  return p_sale_id;
end;
$function$;
