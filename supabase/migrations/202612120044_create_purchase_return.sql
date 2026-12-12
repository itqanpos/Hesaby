-- ============================================================================
-- 202612120044_create_purchase_return.sql
--
-- دالة واحدة لمرتجع الشراء (مرتجع لمورد) — كل حاجة في معاملة واحدة.
--
-- بياخد من العميل: الشركة، الفرع، المورد، الفاتورة الأصلية (اختياري لكن
-- مستحسن)، تاريخ، بنود، طريقة الاسترداد، ملاحظات.
--
-- بيعمل:
--   1) رقم مرتجع `PRET-<year>-0001` من عدّاد مستقل.
--   2) هيدر `purchase_returns` + بنود `purchase_return_items` (بتكلفة
--      الشراء الأصلية من بند الفاتورة، مش متوسط تكلفة الفرع).
--   3) حركة مخزون `return_out` بكمية **سالبة** (نفس اتفاقية sale_out) على
--      مخزن الفرع الرئيسي، بتكلفة الشراء، ومرجعها المرتجع.
--   4) لو الاسترداد نقدي/بطاقة: حركة كاش `in` بمصدر `purchase_return` على
--      حساب النوع المناسب — وبتخضع لحارس الوردية زي أي حركة نقدية.
--      لو «خصم من المستحق»: مفيش أي حركة كاش.
--
-- ممنوع ترجيع أكتر من الكمية المشتراة في بند الفاتورة بعد خصم المرتجعات
-- السابقة لنفس البند.
--
-- رصيد المورد في التطبيق بعد كده = مشتريات مؤكدة − دفعات − مرتجعات مؤكدة.
-- ============================================================================

create or replace function public.create_purchase_return(
  p_company_id    uuid,
  p_branch_id     uuid,
  p_supplier_id   uuid,
  p_purchase_id   uuid,
  p_return_date   date,
  p_items         jsonb,
  p_refund_method text default 'credit',
  p_notes         text default null
)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_actor        uuid := auth.uid();
  v_year         integer := extract(year from coalesce(p_return_date, current_date))::integer;
  v_seq          integer;
  v_number       text;
  v_return_id    uuid;
  v_item         jsonb;
  v_purchase_item public.purchase_items;
  v_qty          numeric(15,4);
  v_cost         numeric(15,4);
  v_already      numeric(15,4);
  v_total        numeric(15,4) := 0;
  v_warehouse_id uuid;
  v_account_id   uuid;
  v_account_type text;
begin
  if v_actor is null then
    raise exception using errcode = 'P0001', message = 'not_authenticated';
  end if;

  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception using errcode = 'P0001', message = 'permission_denied';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception using errcode = 'P0001', message = 'return_without_items';
  end if;

  if coalesce(p_refund_method, 'credit') not in ('credit', 'cash', 'card') then
    raise exception using errcode = 'P0001', message = 'invalid_refund_method';
  end if;

  -- مخزن الفرع الرئيسي: حركة المرتجع بتتكتب عليه زي حركة الشراء.
  select w.id into v_warehouse_id
    from public.warehouses w
   where w.company_id = p_company_id
     and w.branch_id = p_branch_id
     and w.kind = 'main'
   order by w.created_at
   limit 1;

  if v_warehouse_id is null then
    raise exception using errcode = 'P0001', message = 'no_main_warehouse';
  end if;

  -- رقم المرتجع
  insert into public.company_invoice_counters (company_id, year, last_purchase_return_number)
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_purchase_return_number =
          coalesce(public.company_invoice_counters.last_purchase_return_number, 0) + 1,
        updated_at = now()
  returning last_purchase_return_number into v_seq;

  v_number := format('PRET-%s-%s', v_year, lpad(v_seq::text, 4, '0'));

  insert into public.purchase_returns (
    company_id, branch_id, supplier_id, purchase_id, return_number,
    return_date, refund_method, notes, status, created_by
  ) values (
    p_company_id, p_branch_id, p_supplier_id, p_purchase_id, v_number,
    coalesce(p_return_date, current_date), coalesce(p_refund_method, 'credit'),
    nullif(btrim(coalesce(p_notes, '')), ''), 'confirmed', v_actor
  )
  returning id into v_return_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    v_qty := (v_item->>'quantity')::numeric;

    if v_qty is null or v_qty <= 0 then
      raise exception using errcode = 'P0001', message = 'invalid_return_quantity';
    end if;

    v_cost := null;

    -- تكلفة الشراء الأصلية من بند الفاتورة، والتحقق من الكمية.
    if nullif(btrim(coalesce(v_item->>'purchase_item_id', '')), '') is not null then
      select * into v_purchase_item
        from public.purchase_items
       where id = (v_item->>'purchase_item_id')::uuid
         and company_id = p_company_id;

      if v_purchase_item.id is null then
        raise exception using errcode = 'P0001', message = 'purchase_item_not_found';
      end if;

      select coalesce(sum(pri.quantity), 0) into v_already
        from public.purchase_return_items pri
        join public.purchase_returns pr on pr.id = pri.return_id
       where pri.purchase_item_id = v_purchase_item.id
         and pr.status = 'confirmed';

      if v_already + v_qty > v_purchase_item.quantity then
        raise exception using
          errcode = 'P0001',
          message = 'return_exceeds_purchased',
          detail  = format('purchased %s, already returned %s, asked %s',
                           v_purchase_item.quantity, v_already, v_qty);
      end if;

      v_cost := v_purchase_item.unit_cost;
    end if;

    -- لو مفيش بند فاتورة، التكلفة لازم تيجي من الطلب صراحةً.
    if v_cost is null then
      v_cost := (v_item->>'unit_cost')::numeric;
      if v_cost is null then
        raise exception using errcode = 'P0001', message = 'unit_cost_required';
      end if;
    end if;

    insert into public.purchase_return_items (
      company_id, return_id, purchase_item_id, product_id, unit_id,
      quantity, unit_cost, line_total, notes
    ) values (
      p_company_id, v_return_id,
      nullif(btrim(coalesce(v_item->>'purchase_item_id', '')), '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty, v_cost, v_qty * v_cost,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );

    v_total := v_total + (v_qty * v_cost);

    -- حركة المخزون: سالبة زي sale_out.
    insert into public.stock_movements (
      company_id, branch_id, product_id, movement_type, quantity,
      unit_cost, reference_type, reference_id, notes, created_by, unit_id, warehouse_id
    ) values (
      p_company_id, p_branch_id, (v_item->>'product_id')::uuid, 'return_out', -v_qty,
      v_cost, 'purchase_return', v_return_id, 'مرتجع شراء ' || v_number, v_actor,
      (v_item->>'unit_id')::uuid, v_warehouse_id
    );
  end loop;

  update public.purchase_returns
     set subtotal = v_total, total = v_total, updated_at = now()
   where id = v_return_id;

  -- الاسترداد النقدي: فلوس بترجع لنا، فحركة `in` على حساب النوع المطلوب.
  if coalesce(p_refund_method, 'credit') in ('cash', 'card') then
    v_account_type := case when p_refund_method = 'cash' then 'cash' else 'card' end;
    v_account_id := public.cash_default_account_id(p_company_id, v_account_type);
    if v_account_id is null then
      raise exception using errcode = 'P0001', message = 'no_cash_account';
    end if;

    insert into public.cash_transactions (
      company_id, branch_id, account_id, direction, amount,
      source_type, source_id, reference, notes, transaction_date, recorded_by
    ) values (
      p_company_id, p_branch_id, v_account_id, 'in', v_total,
      'purchase_return', v_return_id, 'مرتجع شراء ' || v_number,
      'استرداد من مورد', coalesce(p_return_date, current_date)::timestamptz, v_actor
    );
  end if;

  return v_return_id;
end;
$function$;

comment on function public.create_purchase_return(uuid, uuid, uuid, uuid, date, jsonb, text, text) is
  'Creates a purchase return: header, items, return_out stock movements at the '
  'original purchase cost, and a cash-in movement when the supplier refunds. '
  'One transaction: any failure writes nothing.';

revoke execute on function public.create_purchase_return(uuid, uuid, uuid, uuid, date, jsonb, text, text)
  from public, anon;
grant execute on function public.create_purchase_return(uuid, uuid, uuid, uuid, date, jsonb, text, text)
  to authenticated;
