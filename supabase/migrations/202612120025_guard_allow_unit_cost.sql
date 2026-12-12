-- 202612120025_guard_allow_unit_cost.sql
--
-- تثبيت تكلفة الوحدة على سطر البيع محتاج الكتابة على sale_items بعد التأكيد
-- (تريجر aa_sale_cost_snapshot المؤجّل). حارس `guard_sale_items_mutation`
-- بيرفض أي تعديل على سطور فاتورة مش draft، فكان هيمنع الكتابة.
--
-- التعديل: استثناء واحد ضيّق — لو التعديل الوحيد على السطر هو `unit_cost`
-- (و`updated_at` اللي بيتغيّر لوحده)، عدّي. أي تعديل تاني على كمية أو سعر
-- أو وحدة أو صنف أو فاتورة بيتشغّل عليه نفس الرفض بالحرف.
--
-- ده تغيير في حارس بيانات، مش في منطق الفلوس: مفيش أي مسار بيسمح بتغيير
-- كمية أو سعر فاتورة مؤكدة.

create or replace function public.guard_sale_items_mutation()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_sale_id uuid;
  v_status  text;
begin
  if tg_op = 'DELETE' then
    v_sale_id := old.sale_id;
  else
    v_sale_id := new.sale_id;
  end if;

  select status into v_status from public.sales where id = v_sale_id;

  if v_status is null then
    raise exception
      'Parent sale % not found', v_sale_id
      using errcode = 'check_violation';
  end if;

  if v_status <> 'draft' then
    -- الاستثناء الوحيد: تثبيت التكلفة. كل الأعمدة التانية لازم تفضل زي ما هي.
    if tg_op = 'UPDATE'
       and new.unit_cost is distinct from old.unit_cost
       and row(
             new.sale_id, new.company_id, new.product_id, new.unit_id,
             new.quantity, new.unit_price, new.line_total, new.notes
           ) is not distinct from row(
             old.sale_id, old.company_id, old.product_id, old.unit_id,
             old.quantity, old.unit_price, old.line_total, old.notes
           )
    then
      return new;
    end if;

    raise exception
      'Cannot modify items of a % sale', v_status
      using errcode = 'check_violation';
  end if;

  return coalesce(new, old);
end;
$$;
