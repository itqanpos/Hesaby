-- 202612240001_purchase_status_on_create.sql
-- باج «حفظ كمسودة»: شيت الشراء كان بيحفظ المسودة **مؤكدة** لو فيها مبلغ مدفوع،
-- لأن create_purchase_with_payment بتختم بـ status = 'confirmed' لكل نداء،
-- وكمان بتعمل supplier_payments (واللي بيولّد حركة كاش) قبل التأكيد.
-- يعني الفلوس كانت تطلع من الدرج على فاتورة لسه draft.
--
-- الإصلاح: الدالة تاخد p_status (افتراضي 'confirmed' عشان أي نداء قديم مايتغيرش):
--   * 'draft'     → الفاتورة تفضل draft، و paid_amount يتخزن زي ما هو،
--                   ومفيش supplier_payments ولا حركة كاش.
--   * 'confirmed' → زي الأول بالظبط.
-- وكمان trigger بيكمّل الدفعة لما المسودة المدفوعة تتأكد بعدين.
--
-- التوقيع القديم لازم يتشال الأول، وإلا النداء القديم يبقى غامض بين overload‑ين.

-- التوقيع القديم لازم يتشال قبل إنشاء الجديد: من غير الحذف ده تفضل نسختين
-- من الدالة في نفس السكيما، وPostgREST ممكن يرفض يختار بينهم لنداءات
-- التطبيق القديم (١٢ باراميتر) وده بيكسر حفظ فواتير الشراء.
drop function if exists public.create_purchase_with_payment(uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text, uuid);

CREATE OR REPLACE FUNCTION public.create_purchase_with_payment(p_company_id uuid, p_branch_id uuid, p_supplier_id uuid, p_purchase_date date, p_items jsonb, p_discount numeric DEFAULT 0, p_tax_amount numeric DEFAULT 0, p_paid_amount numeric DEFAULT 0, p_payment_method text DEFAULT 'cash'::text, p_notes text DEFAULT NULL::text, p_invoice_number text DEFAULT NULL::text, p_warehouse_id uuid DEFAULT NULL::uuid, p_status text DEFAULT 'confirmed'::text)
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
  v_status       text := lower(coalesce(btrim(p_status), 'confirmed'));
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

  if v_status not in ('draft', 'confirmed') then
    raise exception using errcode = '22023', message = 'invalid_purchase_status';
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

  -- المبلغ المدفوع بيتخزن على الفاتورة في الحالتين. لكن الدفعة نفسها (واللي
  -- بتولّد حركة الكاش من الـtrigger على supplier_payments) مش بتتكتب غير لما
  -- الفاتورة تبقى مؤكدة: مسودة مدفوعة معناها «هندفع»، مش إن الدرج اتحرك.
  if v_paid > 0 then
    if v_status = 'confirmed' then
      insert into public.supplier_payments (
        company_id, supplier_id, purchase_id, amount, payment_method,
        payment_date, notes, created_by
      ) values (
        p_company_id, p_supplier_id, v_purchase_id, v_paid,
        coalesce(p_payment_method, 'cash'), p_purchase_date,
        'دفعة عند الإنشاء', v_actor
      );
    end if;

    update public.purchases
       set paid_amount = v_paid
     where id = v_purchase_id;
  end if;

  if v_status = 'confirmed' then
    -- حركات المخزون و confirmed_at بيجوا من الـtrigger على الانتقال
    -- draft -> confirmed، فالتحديث ده هو اللي بيشغّله.
    update public.purchases
       set status = 'confirmed'
     where id = v_purchase_id;
  end if;

  return v_purchase_id;
end;
$function$;

-- لما مسودة مدفوعة تتأكد بعدين: الدفعة اللي اتأجلت بتتكتب مرة واحدة، ومنها
-- بيطلع حركة الكاش (trg_cash_supplier_payment_insert على supplier_payments).
create or replace function public.purchases_payment_on_confirm()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $fn$
begin
  if old.status = 'draft' and new.status = 'confirmed'
     and coalesce(new.paid_amount, 0) > 0
     and not exists (
       select 1 from public.supplier_payments p where p.purchase_id = new.id
     ) then
    insert into public.supplier_payments (
      company_id, supplier_id, purchase_id, amount, payment_method,
      payment_date, notes, created_by
    ) values (
      new.company_id, new.supplier_id, new.id, new.paid_amount,
      coalesce(new.payment_method, 'cash'), new.purchase_date,
      'دفعة عند التأكيد', auth.uid()
    );
  end if;
  return new;
end;
$fn$;

drop trigger if exists trg_purchases_payment_on_confirm on public.purchases;
create trigger trg_purchases_payment_on_confirm
  after update on public.purchases
  for each row
  execute function public.purchases_payment_on_confirm();

revoke all on function public.purchases_payment_on_confirm() from public, anon;
grant execute on function public.purchases_payment_on_confirm() to authenticated, service_role;

-- الصلاحيات على التوقيع الجديد زي القديمة بالظبط.
revoke all on function public.create_purchase_with_payment(uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text, uuid, text) from public, anon;
grant execute on function public.create_purchase_with_payment(uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text, uuid, text) to authenticated, service_role;
