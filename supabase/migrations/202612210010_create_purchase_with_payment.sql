-- 202612210010_create_purchase_with_payment.sql
-- ٢ توقيعها اتغيّر — create_purchase_with_payment(p_company_id uuid, p_branch_id uuid, p_supplier_id uuid, p_purchase_date date, p_items jsonb, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_payment_method text, p_notes text, p_invoice_number text, p_warehouse_id uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

-- التوقيع القديم اللي في الريبو مش موجود على الحي. لازم يتشال الأول،
-- وإلا هيفضل overload قديم شغال جنب الجديد.
drop function if exists public.create_purchase_with_payment(p_company_id uuid, p_branch_id uuid, p_supplier_id uuid, p_purchase_date date, p_items jsonb, p_discount numeric DEFAULT 0, p_tax_amount numeric DEFAULT 0, p_paid_amount numeric DEFAULT 0, p_payment_method text DEFAULT 'cash'::text, p_notes text DEFAULT NULL::text, p_invoice_number text DEFAULT NULL::text, p_warehouse_id uuid DEFAULT NULL::uuid);

CREATE OR REPLACE FUNCTION public.create_purchase_with_payment(p_company_id uuid, p_branch_id uuid, p_supplier_id uuid, p_purchase_date date, p_items jsonb, p_discount numeric DEFAULT 0, p_tax_amount numeric DEFAULT 0, p_paid_amount numeric DEFAULT 0, p_payment_method text DEFAULT 'cash'::text, p_notes text DEFAULT NULL::text, p_invoice_number text DEFAULT NULL::text, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor        uuid := auth.uid();
  v_warehouse_id uuid;
  v_invoice      text;
  v_purchase_id  uuid;
  v_item         jsonb;
  v_paid         numeric(15,4) := coalesce(p_paid_amount, 0);
  v_total        numeric(15,4);
begin
  if v_actor is null then
    raise exception using errcode = 'P0001', message = 'not_authenticated';
  end if;

  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception using errcode = 'P0001', message = 'permission_denied';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception using errcode = 'P0001', message = 'purchase_without_items';
  end if;

  if v_paid < 0 then
    raise exception using errcode = 'P0001', message = 'paid_amount_negative';
  end if;

  v_invoice := nullif(btrim(coalesce(p_invoice_number, '')), '');
  if v_invoice is null then
    v_invoice := public.next_purchase_invoice_number(p_company_id);
  end if;

  -- مخزن الفاتورة: اللي الكاشير اختاره، وإلا الافتراضي للفرع. لازم يتحدد قبل
  -- التأكيد لأن حركة المخزون بتتكتب وقتها.
  if p_warehouse_id is not null then
    select w.id into v_warehouse_id
      from public.warehouses w
     where w.id = p_warehouse_id
       and w.company_id = p_company_id
       and w.kind = 'main'
       and w.is_active is not false
       and (w.branch_id = p_branch_id or w.branch_id is null);

    if v_warehouse_id is null then
      raise exception using errcode = '22023', message = 'invalid_warehouse';
    end if;
  else
    select w.id into v_warehouse_id
      from public.warehouses w
     where w.company_id = p_company_id
       and w.branch_id = p_branch_id
       and w.kind = 'main'
       and w.is_active is not false
     order by w.is_default desc, w.created_at
     limit 1;
  end if;

  insert into public.purchases (
    company_id, branch_id, supplier_id, purchase_date, invoice_number,
    discount, tax_amount, paid_amount, payment_method, notes, status, created_by,
    warehouse_id
  ) values (
    p_company_id, p_branch_id, p_supplier_id, p_purchase_date, v_invoice,
    coalesce(p_discount, 0), coalesce(p_tax_amount, 0), 0,
    coalesce(p_payment_method, 'cash'),
    nullif(btrim(coalesce(p_notes, '')), ''), 'draft', v_actor,
    v_warehouse_id
  )
  returning id into v_purchase_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    insert into public.purchase_items (
      company_id, purchase_id, product_id, unit_id,
      quantity, unit_cost, line_total, notes
    ) values (
      p_company_id,
      v_purchase_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_cost')::numeric,
      (v_item->>'quantity')::numeric * (v_item->>'unit_cost')::numeric,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  select total into v_total from public.purchases where id = v_purchase_id;

  if v_paid > coalesce(v_total, 0) then
    raise exception using
      errcode = 'P0001',
      message = 'paid_amount_exceeds_total',
      detail  = format('paid %s > total %s', v_paid, v_total);
  end if;

  if v_paid > 0 then
    insert into public.supplier_payments (
      company_id, supplier_id, purchase_id, amount, payment_method,
      payment_date, notes, created_by
    ) values (
      p_company_id, p_supplier_id, v_purchase_id, v_paid,
      coalesce(p_payment_method, 'cash'), p_purchase_date,
      'دفعة عند الإنشاء', v_actor
    );

    update public.purchases
       set paid_amount = v_paid
     where id = v_purchase_id;
  end if;

  update public.purchases
     set status = 'confirmed'
   where id = v_purchase_id;

  return v_purchase_id;
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.create_purchase_with_payment(uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text, uuid) from public, anon;
grant execute on function public.create_purchase_with_payment(uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text, uuid) to authenticated, service_role;

-- md5(prosrc) على الحي: 9c1bb29bdb6f60af6fc8274e6dce3f25
