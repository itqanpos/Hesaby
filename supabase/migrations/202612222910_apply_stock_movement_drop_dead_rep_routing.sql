-- ============================================================================
-- Migration : 202612222910_apply_stock_movement_drop_dead_rep_routing.sql
-- Purpose   : شيل بلوك توجيه مخزن المندوب الميّت من `apply_stock_movement`.
--
-- البلوك ده كان بيقرا `sales_reps.warehouse_id` ويحوّل `new.warehouse_id` لمخزن
-- العهدة — لكنه بيشتغل AFTER، أي بعد ما التريجر BEFORE
-- (`stock_movements_fill_warehouse`) يكون خلّص، والصف اتكتب بالمخزن النهائي في
-- `warehouse_balances`. النتيجة: البلوك ما كانش بيغيّر وجهة الحركة، بس كان
-- بيخلّي في الكود مسارين للتوجيه — وده اللي خلّى تشخيص البلاغ يلف حوالين
-- المصدر الصح.
--
-- بعد 2900 بقى `stock_movements_fill_warehouse` هو المصدر الوحيد للمخزن.
-- التغيير: حذف البلوك بس (تعليق يوضّح ليه). مفيش أي تغيير تاني في الدالة —
-- الباقي مطابق لـ202612191000 (فحص رصيد المخزن، جانب العهدة، جانب الفرع).
--
-- التراجع: supabase/rollbacks/ROLLBACK_2910_apply_stock_movement.sql
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.apply_stock_movement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_qty      numeric(15,4);
  v_avg      numeric(15,4);
  v_new_qty  numeric(15,4);
  v_new_avg  numeric(15,4);
  v_in_cost  numeric(15,4);
  v_is_rep   boolean := false;
  v_rep_id   uuid;
  v_rep_wh   uuid;
  v_avail    numeric;
  v_prod_cost numeric(15,4);
  v_src_branch uuid;
  v_src_avg    numeric(15,4);
  v_wh_qty   numeric(15,4);
begin
  -- 0أ. التحويل بين الفروع: الحركة الواردة بتاخد متوسط تكلفة الفرع المصدر.
  if new.movement_type = 'transfer_in' and new.unit_cost is null
     and new.reference_type = 'transfer' and new.reference_id is not null then

    select sm.branch_id into v_src_branch
      from public.stock_movements sm
     where sm.reference_type = 'transfer'
       and sm.reference_id = new.reference_id
       and sm.product_id    = new.product_id
       and sm.movement_type = 'transfer_out'
     order by sm.created_at, sm.id
     limit 1;

    if v_src_branch is not null then
      select average_cost into v_src_avg
        from public.inventory_balances
       where branch_id = v_src_branch and product_id = new.product_id;

      new.unit_cost := coalesce(v_src_avg, 0);
    end if;
  end if;

  -- 0ب. تكلفة الوحدة الواردة لو الحركة جاية من غير unit_cost.
  if new.unit_cost is null and new.quantity > 0 then
    select nullif(cost_price, 0) into v_prod_cost
      from public.products where id = new.product_id;
    if v_prod_cost is not null then
      new.unit_cost := v_prod_cost;
    end if;
  end if;

  -- (بلوك توجيه مخزن المندوب اتشال في 041: stock_movements_fill_warehouse
  --  بقى المصدر الوحيد للمخزن، وهي BEFORE INSERT فبتشتغل قبل الدالة دي.)

  -- 2. حركة عهدة (نقل بين المخزن الرئيسي ومخزن العهدة).
  if new.movement_type in ('custody_in', 'custody_out')
     or new.reference_type = 'custody_transfer' then

    if new.quantity < 0 then
      if new.warehouse_id is null then
        raise exception 'custody_out without a source warehouse for product %', new.product_id
          using errcode = 'check_violation';
      end if;

      select coalesce(quantity_on_hand, 0) into v_avail
        from public.warehouse_balances
       where warehouse_id = new.warehouse_id
         and product_id   = new.product_id;

      if coalesce(v_avail, 0) < 0 then
        raise exception 'Insufficient stock in source warehouse % for product %: available %, attempted %',
          new.warehouse_id, new.product_id, coalesce(v_avail, 0) - new.quantity, abs(new.quantity)
          using errcode = 'check_violation';
      end if;
    end if;

    if new.warehouse_id is not null then
      select (kind = 'rep_custody') into v_is_rep
        from public.warehouses where id = new.warehouse_id;
    end if;

    if coalesce(v_is_rep, false) then
      return new;  -- جانب العهدة: ما يمسّش أرصدة الفرع
    end if;

    -- جانب الفرع: الصافي يتغيّر بالحركة نفسها، ومتوسط التكلفة ما يتغيّرش.
    insert into public.inventory_balances (company_id, branch_id, product_id, quantity_on_hand, average_cost)
    values (new.company_id, new.branch_id, new.product_id, 0, 0)
    on conflict (branch_id, product_id) do nothing;

    update public.inventory_balances
       set quantity_on_hand = quantity_on_hand + new.quantity,
           last_movement_at = now()
     where branch_id = new.branch_id and product_id = new.product_id;

    return new;
  end if;

  -- 2ب. حركة على مخزن عهدة من غير النوعين فوق: ما تمسّش أرصدة الفرع.
  if new.warehouse_id is not null then
    select (kind = 'rep_custody') into v_is_rep from public.warehouses where id = new.warehouse_id;

    if coalesce(v_is_rep, false) then
      if new.quantity < 0 then
        select coalesce(quantity_on_hand, 0) into v_avail
        from public.warehouse_balances
        where warehouse_id = new.warehouse_id and product_id = new.product_id;

        if coalesce(v_avail, 0) < 0 then
          raise exception 'Insufficient custody stock for product %: available %, attempted %',
            new.product_id, coalesce(v_avail, 0) - new.quantity, abs(new.quantity) using errcode = 'check_violation';
        end if;
      end if;
      return new;
    end if;
  end if;

  -- 3. الحركة العادية: رصيد الفرع + رصيد المخزن
  insert into public.inventory_balances (company_id, branch_id, product_id, quantity_on_hand, average_cost)
  values (new.company_id, new.branch_id, new.product_id, 0, 0)
  on conflict (branch_id, product_id) do nothing;

  select quantity_on_hand, average_cost into v_qty, v_avg
    from public.inventory_balances where branch_id = new.branch_id and product_id = new.product_id for update;

  if new.quantity < 0 then
    v_new_qty := v_qty + new.quantity;
    if v_new_qty < 0 then
      raise exception 'Insufficient stock for branch %, product %: current %, attempted %', new.branch_id, new.product_id, v_qty, new.quantity using errcode = 'check_violation';
    end if;
    v_new_avg := v_avg;
  else
    v_in_cost := coalesce(new.unit_cost, nullif(v_avg, 0), 0);
    v_new_qty := v_qty + new.quantity;
    if v_new_qty = 0 then v_new_avg := 0; else v_new_avg := (v_qty * v_avg + new.quantity * v_in_cost) / v_new_qty; end if;
  end if;

  update public.inventory_balances
     set quantity_on_hand = v_new_qty, average_cost = v_new_avg, last_movement_at = now()
   where branch_id = new.branch_id and product_id = new.product_id;

  -- رصيد المخزن اللي الحركة عليه: ده اللي بيخلي كل مخزن لوحده.
  --
  -- الرصيد بيتقرا من `warehouse_balances` — view على دفتر الحركات نفسه.
  -- مفيش جدول رصيد تاني بيتكتب، فالدفتر هو مصدر الحقيقة الوحيد.
  -- الحركة الحالية داخلة في الـview (التريجر AFTER)، فالمتاح قبلها =
  -- الرصيد الظاهر ناقص كمية الحركة.
  if new.warehouse_id is not null then
    select coalesce(sum(ws.quantity_on_hand), 0) into v_wh_qty
      from public.warehouse_balances ws
     where ws.warehouse_id = new.warehouse_id
       and ws.product_id   = new.product_id;

    if coalesce(v_wh_qty, 0) < 0 then
      raise exception 'Insufficient stock in warehouse % for product %: available %, attempted %',
        new.warehouse_id, new.product_id, coalesce(v_wh_qty, 0) - new.quantity, abs(new.quantity)
        using errcode = 'check_violation';
    end if;
  end if;

  return new;
end;
$function$;

commit;
