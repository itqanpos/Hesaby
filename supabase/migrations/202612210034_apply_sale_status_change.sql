-- 202612210034_apply_sale_status_change.sql
-- ٣ منطقها مختلف — apply_sale_status_change()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.apply_sale_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item      record;
  v_has_items boolean;
  v_factor    numeric;
  v_unit_cost numeric;
begin
  if new.status <> old.status then
    if old.status = 'draft' and new.status = 'confirmed' then
      select exists (select 1 from public.sale_items where sale_id = old.id) into v_has_items;
      if not v_has_items then
        raise exception 'Cannot confirm sale % without items', old.id using errcode = 'check_violation';
      end if;
      for v_item in select product_id, quantity, unit_price, unit_id from public.sale_items where sale_id = old.id loop
        v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);
        select coalesce(ib.average_cost, p.cost_price, 0) into v_unit_cost
          from public.products p
          left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = new.branch_id
         where p.id = v_item.product_id;
        if v_unit_cost is null then v_unit_cost := 0; end if;
        insert into public.stock_movements (company_id, branch_id, product_id, movement_type, quantity, unit_cost, reference_type, reference_id, created_by)
        values (new.company_id, new.branch_id, v_item.product_id, 'sale_out', -(v_item.quantity * v_factor), v_unit_cost, 'sale', new.id, auth.uid());
      end loop;
      new.confirmed_at := now();
      new.cancelled_at := null;
    elsif old.status = 'draft' and new.status = 'cancelled' then
      new.cancelled_at := now();
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      for v_item in select product_id, quantity, unit_price, unit_id from public.sale_items where sale_id = old.id loop
        v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);
        select coalesce(ib.average_cost, p.cost_price, 0) into v_unit_cost
          from public.products p
          left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = new.branch_id
         where p.id = v_item.product_id;
        if v_unit_cost is null then v_unit_cost := 0; end if;
        insert into public.stock_movements (company_id, branch_id, product_id, movement_type, quantity, unit_cost, reference_type, reference_id, created_by)
        values (new.company_id, new.branch_id, v_item.product_id, 'return_in', v_item.quantity * v_factor, v_unit_cost, 'sale', new.id, auth.uid());
      end loop;

      -- الإلغاء بيسيب أثر الدفعات في الجدول وبيعلّمها معكوسة، مش بيمسحها:
      -- «العميل دفع 7 جنيه يوم كذا» سؤال بيتبني عليه، والإجابة ما تختفيش.
      -- المجموع بيبقى صفر لأن كل قراءة بقت من `sale_payments_effective`.
      update public.sale_payments
         set reversed_at = now(),
             reversed_by = auth.uid()
       where sale_id = new.id
         and reversed_at is null;

      -- `payment_status` بيتحسب تحت من `paid_amount`، فمش بنكتبه هنا.
      new.paid_amount := 0;
      new.cancelled_at := now();
    else
      raise exception 'Invalid sale status transition: % -> %', old.status, new.status using errcode = 'check_violation';
    end if;
  else
    if old.status = 'draft' then
      new.total := new.subtotal - new.discount + new.tax_amount;
    elsif old.status = 'confirmed' then
      -- النسخة الأصلية: تمنع أي تعديل بعد التأكيد
      if (new.subtotal        is distinct from old.subtotal)
         or (new.discount      is distinct from old.discount)
         or (new.tax_amount    is distinct from old.tax_amount)
         or (new.total         is distinct from old.total)
         or (new.paid_amount   is distinct from old.paid_amount)
         or (new.branch_id     is distinct from old.branch_id)
         or (new.customer_id   is distinct from old.customer_id)
         or (new.sale_date     is distinct from old.sale_date)
         or (new.invoice_number is distinct from old.invoice_number)
      then
        raise exception 'Cannot modify a % sale except notes', old.status using errcode = 'check_violation';
      end if;
    else
      if (new.subtotal        is distinct from old.subtotal)
         or (new.discount      is distinct from old.discount)
         or (new.tax_amount    is distinct from old.tax_amount)
         or (new.total         is distinct from old.total)
         or (new.paid_amount   is distinct from old.paid_amount)
         or (new.branch_id     is distinct from old.branch_id)
         or (new.customer_id   is distinct from old.customer_id)
         or (new.sale_date     is distinct from old.sale_date)
         or (new.invoice_number is distinct from old.invoice_number)
      then
        raise exception 'Cannot modify a % sale except notes', old.status using errcode = 'check_violation';
      end if;
    end if;
  end if;

  if new.paid_amount <= 0 then
    new.payment_status := 'unpaid';
  elsif new.paid_amount >= new.total then
    new.payment_status := 'paid';
  else
    new.payment_status := 'partial';
  end if;

  return new;
end;
$function$;

-- md5(prosrc) على الحي: e19d0e7b7d3cd5d995feee72ff82321d
