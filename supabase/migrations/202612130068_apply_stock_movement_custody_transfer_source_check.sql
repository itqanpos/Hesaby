-- ============================================================================
-- 202612130068_apply_stock_movement_custody_transfer_source_check.sql
-- PREPARED — reviewed by the owner before it runs. Do not execute unattended.
--
-- Problem
--   public.apply_stock_movement() is the AFTER INSERT trigger on stock_movements.
--   For any movement that is not aimed at a rep custody warehouse it falls through
--   to the branch path, which checks and updates public.inventory_balances — the
--   branch NET (main warehouses plus rep custody warehouses).
--   A custody transfer out of the main warehouse is an internal move: it lowers the
--   main warehouse and raises the custody warehouse by the same quantity, so the net
--   does not change. But the trigger still checked the net, so as soon as the net was
--   zero (which is exactly the case when a rep custody is negative) the transfer was
--   refused with "Insufficient stock for branch ...: current 0.0000, attempted -2.0000".
--   Evidence on production 2026-12-13 (company محمد): 10 products sat at -24 in a rep
--   custody warehouse that had never been loaded, while the main warehouse ledger held
--   enough stock for all of them; loading it was impossible through any path.
--
-- What this changes
--   1. custody_in / custody_out (and anything with reference_type = 'custody_transfer')
--      are handled before the branch path: availability is read from
--      public.warehouse_balances for the SOURCE warehouse (new.warehouse_id), and the
--      movement returns without touching inventory_balances.
--      warehouse_balances is a view over stock_movements, so inside this AFTER INSERT
--      trigger the view already contains the row being applied; the check therefore
--      tests the resulting balance directly (v_avail < 0) instead of v_avail + quantity,
--      which would have double-counted the movement and refused a transfer that
--      exactly empties the source warehouse.
--   2. Nothing else changes. A real sale (sale_out / return_in on a sale) still goes
--      through the existing custody check or the existing branch-net check exactly as
--      before, and branch-to-branch transfers (transfer_in / transfer_out) are left
--      untouched on purpose — changing those needs its own decision.
--
-- Signature, return type and the trigger binding are unchanged.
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
begin
  -- 0أ. التحويل بين الفروع: الحركة الواردة بتاخد متوسط تكلفة الفرع المصدر
  --     وقت التحويل، مش متوسط الفرع اللي البضاعة داخلة عليه. من غير كده
  --     التحويل بيمسح قيمة البضاعة من الشركة (أو بيخترع لها قيمة).
  --     لو متوسط المصدر صفر بناخد صفر: التحويل بينقل قيمة، مش بيصنعها.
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

  -- 0ب. تكلفة الوحدة الواردة: لو الحركة جاية من غير unit_cost (زي تأكيد جرد
  --    افتتاحي)، بناخدها من سعر تكلفة المنتج. من غير كده متوسط التكلفة يفضل
  --    صفر على منتج جديد، فكل تقرير أرباح من أول جرد بيطلع غلط.
  --    بنملأها بس لما تكون موجبة (بضاعة داخلة) ولما سعر التكلفة أكبر من صفر،
  --    عشان الحركات الخارجة وسلوك الـcoalesce القديم يفضلوا زي ما هما.
  if new.unit_cost is null and new.quantity > 0 then
    select nullif(cost_price, 0) into v_prod_cost
      from public.products where id = new.product_id;
    if v_prod_cost is not null then
      new.unit_cost := v_prod_cost;
    end if;
  end if;

  -- 1. المبيعات والمرتجعات
  if new.reference_type in ('sale', 'sale_return') and new.reference_id is not null then
    if new.reference_type = 'sale' then
      select sales_rep_id into v_rep_id from public.sales where id = new.reference_id;
    else
      select sales_rep_id into v_rep_id from public.sale_returns where id = new.reference_id;
    end if;

    if v_rep_id is not null then
      select warehouse_id into v_rep_wh from public.sales_reps where id = v_rep_id;
      if v_rep_wh is not null then
        new.warehouse_id := v_rep_wh; -- توجيه الحركة لمخزن العهدة
      end if;
    end if;
  end if;

  -- 2. حركة عهدة (نقل داخلي بين المخزن الرئيسي ومخزن العهدة): الفحص على رصيد
  --    المخزن **المصدر** نفسه من warehouse_balances، والـinventory_balances ما
  --    يتلمسش — النقل الداخلي مش بيغيّر صافي الشركة. قبل كده كانت الحركة بتنزل
  --    على مسار الفرع فتتفحص على الصافي، فمندوب عهدته سالبة كان مستحيل يتحمّل.
  if new.movement_type in ('custody_in', 'custody_out')
     or new.reference_type = 'custody_transfer' then

    if new.quantity < 0 then
      if new.warehouse_id is null then
        raise exception 'custody_out without a source warehouse for product %', new.product_id
          using errcode = 'check_violation';
      end if;

      -- warehouse_balances is a VIEW over stock_movements, and an AFTER INSERT
      -- trigger already sees its own row: v_avail is the balance AFTER this
      -- movement, so a negative v_avail is exactly the over-draw to refuse.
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

    return new;  -- نقل داخلي: لا يمس inventory_balances
  end if;

  -- 2. منع المساس بالمخزن الرئيسي إذا كانت الحركة من/إلى عهدة
  if new.warehouse_id is not null then
    select (kind = 'rep_custody') into v_is_rep from public.warehouses where id = new.warehouse_id;
    
    if coalesce(v_is_rep, false) then
      if new.quantity < 0 then
        select coalesce(quantity_on_hand, 0) into v_avail
        from public.warehouse_balances
        where warehouse_id = new.warehouse_id and product_id = new.product_id;

        if v_avail + new.quantity < 0 then
          raise exception 'Insufficient custody stock for product %: available %, attempted %',
            new.product_id, v_avail, abs(new.quantity) using errcode = 'check_violation';
        end if;
      end if;
      return new; -- لا نخصم من inventory_balances
    end if;
  end if;

  -- 3. الكود الأصلي للفروع العادية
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

  return new;
end;
$function$;

-- verification: the custody-transfer branch exists, and the sale path is untouched
do $$
declare
  v_src text;
begin
  select prosrc into v_src from pg_proc where oid = 'public.apply_stock_movement()'::regprocedure;
  if v_src is null then
    raise exception 'apply_stock_movement is missing';
  end if;
  if position('Insufficient stock in source warehouse' in v_src) = 0 then
    raise exception 'the custody-transfer source check was not added';
  end if;
  if position('Insufficient stock for branch' in v_src) = 0 then
    raise exception 'the sale path check disappeared';
  end if;
  if position('Insufficient custody stock for product' in v_src) = 0 then
    raise exception 'the custody sale check disappeared';
  end if;
  raise notice 'apply_stock_movement: custody transfers check the source warehouse; sale path unchanged';
end $$;

commit;
