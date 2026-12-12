-- 202612120025_guard_allow_unit_cost.sql
--
-- تثبيت تكلفة الوحدة على سطر البيع محتاج كتابة على sale_items بعد التأكيد
-- (تريجر aa_sale_cost_snapshot المؤجّل). حارس sale_items بيرفض أي تعديل على
-- سطور فاتورة مش draft، فكان هيمنع الكتابة.
--
-- الأساس: نسخة production الحقيقية من guard_sale_items_mutation (ماخوذة
-- بـ pg_get_functiondef)، والتعديل استثناء واحد ضيّق في فرع UPDATE بس:
-- لو unit_cost هو الأعمدة الوحيدة اللي اتغيرت، عدّي. INSERT وDELETE على
-- فاتورة مش draft مرفوضين زي ما هم، وأي تعديل تاني على كمية أو سعر أو وحدة
-- أو صنف أو فاتورة بيرجع لنفس الرفض بالحرف.

create or replace function public.guard_sale_items_mutation()
returns trigger language plpgsql set search_path to 'public'
as $function$
declare
  v_sale_id uuid;
  v_status  text;
begin
  if tg_op = 'DELETE' then v_sale_id := old.sale_id; else v_sale_id := new.sale_id; end if;
  select status into v_status from public.sales where id = v_sale_id;
  if v_status is null then
    raise exception 'Parent sale % not found', v_sale_id using errcode = 'check_violation';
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

    raise exception 'Cannot modify items of a % sale', v_status using errcode = 'check_violation';
  end if;
  return coalesce(new, old);
end;
$function$;

-- ----------------------------------------------------------------------------
-- تحسين اختياري: recompute_sale_totals ما يكتبش على sales لو الإجمالي زي ما هو.
-- ----------------------------------------------------------------------------
create or replace function public.recompute_sale_totals()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sale_id  uuid;
  v_subtotal numeric(15,4);
  v_current  numeric(15,4);
begin
  if tg_op = 'DELETE' then
    v_sale_id := old.sale_id;
  else
    v_sale_id := new.sale_id;
  end if;

  select coalesce(sum(line_total), 0) into v_subtotal
    from public.sale_items
   where sale_id = v_sale_id;

  select subtotal into v_current from public.sales where id = v_sale_id;

  -- نفس القيمة؟ مفيش داعي نكتب على صف الفاتورة (ولا نطلق تريجراتها).
  if v_current is distinct from v_subtotal then
    update public.sales set subtotal = v_subtotal where id = v_sale_id;
  end if;

  return null;
end;
$$;
