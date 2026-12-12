-- 202612120024_sale_status_change_snapshot_cost.sql
--
-- تثبيت تكلفة الوحدة على سطر البيع وقت تأكيد الفاتورة.
--
-- ليه مش جوه apply_sale_status_change: الدالة دي تريجر BEFORE UPDATE على sales
-- وبتعدّل الصف نفسه (confirmed_at). أي كتابة على sale_items جواها بتشغّل
-- recompute_sale_totals اللي بيعمل update على نفس صف sales → خطأ
-- "tuple to be updated was already modified by an operation triggered by the
-- current command"، وأول تأكيد فاتورة هيفشل.
--
-- الحل: تريجر constraint مؤجّل (deferrable initially deferred) بيشتغل عند
-- COMMIT، يعني بعد ما الـUPDATE الأصلي خلص خلاص. مفيش تعارض ومفيش recursion.
--
-- مفيش أي تعديل على apply_sale_status_change ولا على stock_movements.
-- بيتطلب إن 202612120023 (عمود sale_items.unit_cost) يكون اتشغّل قبله.

create or replace function public.snapshot_sale_line_costs()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_item      record;
  v_factor    numeric;
  v_unit_cost numeric;
begin
  for v_item in
    select id, product_id, unit_id
      from public.sale_items
     where sale_id = new.id
       and unit_cost is null
  loop
    v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);

    select coalesce(nullif(ib.average_cost, 0), p.cost_price, 0)
      into v_unit_cost
      from public.products p
      left join public.inventory_balances ib
        on ib.product_id = p.id
       and ib.branch_id = new.branch_id
     where p.id = v_item.product_id;

    if v_unit_cost is null then
      v_unit_cost := 0;
    end if;

    update public.sale_items
       set unit_cost = v_unit_cost
     where id = v_item.id
       and unit_cost is null;
  end loop;

  return null;
end;
$$;

comment on function public.snapshot_sale_line_costs() is
  'بيثبّت تكلفة الوحدة على سطور الفاتورة وقت التأكيد: متوسط تكلفة الفرع، '
  'ولو صفر أو مش موجود، cost_price بتاع الصنف. مؤجّل لـCOMMIT عشان ما '
  'يتعارضش مع الـBEFORE UPDATE على sales.';

drop trigger if exists aa_sale_cost_snapshot on public.sales;
create constraint trigger aa_sale_cost_snapshot
  after update of status on public.sales
  deferrable initially deferred
  for each row
  when (new.status = 'confirmed' and old.status = 'draft')
  execute function public.snapshot_sale_line_costs();
