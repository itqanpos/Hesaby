begin;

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
  v_leg_shift uuid;
  v_item_id  uuid;
  v_comp     record;
  v_cost     numeric(15,4);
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

  -- رسالة مفهومة بدل خرق القيد العام: التطبيق بيعرض رسالة P0001 العربي زي ما هي.
  if v_paid > v_total then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع % أكبر من إجمالي الفاتورة %',
      v_paid, v_total
      using errcode = 'P0001';
  end if;

  -- المسودة بتتكتب بمدفوع صفر: البنود لسه ما اتكتبتش، وكل بند بيقلّل
  -- `subtotal` المؤقت (تريجر recompute_sale_totals)، فمدفوع مقدماً كان
  -- بيخرق sales_paid_amount_not_exceeding_total من أول بند.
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
    v_subtotal, v_discount, v_tax, v_total, 0,
    'unpaid',
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  -- Insert items — كل بند بمعرّف صنفه ووحدته.
  for v_item in
    select * from jsonb_array_elements(p_payload->'items')
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_unit_id    := nullif(v_item->>'unit_id', '')::uuid;
    v_qty        := coalesce((v_item->>'quantity')::numeric, 0);
    v_price      := coalesce((v_item->>'unit_price')::numeric, 0);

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
    )
    returning id into v_item_id;

    -- الكرتونة المشكّلة: البند نفسه ما بيمشيش في المخزون، والمكوّنات هي اللي
    -- بتتخصم (apply_mixed_carton_stock). البند اللي مالوش 'components'
    -- بيمشي على نفس المسار القديم بالحرف.
    --
    -- نفس المكوّن ممكن ييجي متكرر في نفس البند (نفس الوحدة) — بنجمّع كميته
    -- الأول، لأن القيد UNIQUE(sale_item_id, component_product_id, unit_id)
    -- بيرفض الصف التاني.
    for v_comp in
      select (e->>'component_product_id')::uuid                     as component_product_id,
             (e->>'unit_id')::uuid                                  as unit_id,
             sum(coalesce((e->>'quantity')::numeric, 0))            as quantity,
             max(coalesce((e->>'conversion_factor')::numeric, 1))   as conversion_factor,
             max(coalesce((e->>'unit_cost')::numeric, 0))           as unit_cost,
             max(coalesce((e->>'unit_price')::numeric, 0))          as unit_price
        from jsonb_array_elements(
          coalesce(v_item->'components', '[]'::jsonb)
        ) as e
       group by 1, 2
    loop
      if v_comp.component_product_id is null or v_comp.unit_id is null then
        raise exception 'VALIDATION_FAILED: مكوّن أو وحدة ناقصة في الكرتونة'
          using errcode = 'P0001';
      end if;

      if v_comp.quantity is null or v_comp.quantity <= 0 then
        raise exception 'VALIDATION_FAILED: كمية المكوّن لازم تكون أكبر من صفر'
          using errcode = 'P0001';
      end if;

      if v_comp.conversion_factor is null or v_comp.conversion_factor <= 0 then
        raise exception 'VALIDATION_FAILED: معامل وحدة المكوّن لازم يكون أكبر من صفر'
          using errcode = 'P0001';
      end if;

      if not exists (
        select 1 from public.products p
         where p.id = v_comp.component_product_id
           and p.company_id = p_company_id
      ) then
        raise exception 'VALIDATION_FAILED: مكوّن الكرتونة مش تابع للشركة'
          using errcode = 'P0001';
      end if;

      if not exists (
        select 1 from public.units u
         where u.id = v_comp.unit_id
           and u.company_id = p_company_id
      ) then
        raise exception 'VALIDATION_FAILED: وحدة المكوّن مش تابعة للشركة'
          using errcode = 'P0001';
      end if;

      -- التكلفة من المكوّن نفسه وقت البيع لو الجهاز مبعتهاش، عشان تقارير
      -- الربح ما تطلعش بصفر على بيوع الكرتونة.
      select coalesce(nullif(v_comp.unit_cost, 0), nullif(p.cost_price, 0), 0)
        into v_cost
        from public.products p
       where p.id = v_comp.component_product_id;

      insert into public.sale_item_components (
        company_id, sale_item_id, component_product_id, unit_id,
        quantity, conversion_factor, unit_cost, unit_price
      )
      values (
        p_company_id,
        v_item_id,
        v_comp.component_product_id,
        v_comp.unit_id,
        v_comp.quantity,
        v_comp.conversion_factor,
        coalesce(v_cost, 0),
        v_comp.unit_price
      );
    end loop;
  end loop;

  -- Payment legs, still on the draft: the confirmation below records them.
  for v_pay in
    select * from jsonb_array_elements(
      coalesce(p_payload->'payments', '[]'::jsonb)
    )
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    -- الوردية اللي الفلوس دي اتقبضت فيها وقت ما البيعة حصلت. الجهاز بيبعتها
    -- في رجل الدفع وهو أوفلاين؛ من غيرها حارس الحركة النقدية بيختمها بوردية
    -- **وقت المزامنة** (أو يرفض البيعة لو مفيش وردية مفتوحة)، فالفلوس تتحسب
    -- على درج غلط أو البيعة تفضل عالقة في الطابور.
    --
    -- مش بنشترط إن الوردية لسه مفتوحة: البيعة الأوفلاين بتتزامن بعد ساعات
    -- وأحيانًا بعد ما الوردية تقفل، والفلوس مكانها الدرج ده.
    v_leg_shift := null;
    if nullif(v_pay->>'shift_id', '') is not null then
      select s.id
        into v_leg_shift
        from public.shifts s
       where s.id = (v_pay->>'shift_id')::uuid
         and s.company_id = p_company_id
         and s.user_id = auth.uid();

      if v_leg_shift is not null then
        perform public.hesaby_guard_mark('shift_replay');
      end if;
    end if;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by, shift_id
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      coalesce(nullif(v_pay->>'payment_method', ''), 'cash'),
      auth.uid(),
      v_leg_shift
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

  -- المدفوع بعد ما البنود اتكتبت والإجمالي بقى كامل. تريجر sales بيحسب
  -- payment_status من المدفوع/الإجمالي، فمش محتاجين نكتبها هنا.
  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  -- Confirm — fires stock, cash, and customer-balance triggers.
  update public.sales
  set status = 'confirmed',
      confirmed_at = now()
  where id = v_sale_id;

  return v_sale_id;
end;
$function$;

commit;
