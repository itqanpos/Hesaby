-- 202612210029_apply_sale_return_status_change.sql
-- ٣ منطقها مختلف — apply_sale_return_status_change()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.apply_sale_return_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item           record;
  v_sale_status    text;
  v_factor         numeric;
  v_paid           numeric(15,4);
  v_refunded       numeric(15,4);
  v_available      numeric(15,4);
  v_cash           numeric(15,4) := 0;
  v_credit         numeric(15,4) := 0;
  v_unit_cost      numeric(15,4);
begin
  if old.status = 'cancelled' then
    raise exception 'Cannot modify a cancelled return'
      using errcode = '23514';
  end if;

  if old.status = 'draft' and new.status = 'confirmed' then
    if not exists (
      select 1 from public.sale_return_items where return_id = new.id
    ) then
      raise exception 'Cannot confirm a return without items'
        using errcode = '23514';
    end if;

    if new.refund_method = 'credit_note' and new.customer_id is null then
      raise exception 'credit_note refund requires a customer'
        using errcode = '23514';
    end if;

    -- مرتجع مستقل (بدون فاتورة) وبدون عميل: الفلوس بتخرج من درج الوردية
    -- ومحدش بيتخصم من رصيده، فالاسترداد النقدي بس هو المسموح. الرصيد الدائن
    -- (credit_note) محتاج عميل — الفحص بتاعه فوق.
    if new.sale_id is null and new.customer_id is null
       and new.refund_method <> 'cash' then
      raise exception 'standalone return without a customer must be a cash refund'
        using errcode = '23514',
              hint = 'اختر «استرداد نقدي»، أو سجّل عميل لو الاسترداد رصيد.';
    end if;

    if new.sale_id is not null then
      select status into v_sale_status
        from public.sales
       where id = new.sale_id
         and company_id = new.company_id;

      if v_sale_status != 'confirmed' then
        raise exception 'Cannot confirm a return for a non-confirmed sale'
          using errcode = '23514';
      end if;
    end if;

    -- ------------------------------------------------------------------
    -- The split: cash up to what was collected, the rest as credit
    -- ------------------------------------------------------------------
    if new.refund_method in ('cash', 'card') then
      if new.sale_id is not null then
        select coalesce(s.paid_amount, 0)
          into v_paid
          from public.sales s
         where s.id = new.sale_id
           and s.company_id = new.company_id;

        select coalesce(sum(r.cash_refund_amount), 0)
          into v_refunded
          from public.sale_returns r
         where r.sale_id = new.sale_id
           and r.company_id = new.company_id
           and r.status = 'confirmed'
           and r.refund_method in ('cash', 'card')
           and r.id <> new.id;

        v_available := greatest(coalesce(v_paid, 0) - coalesce(v_refunded, 0), 0);
        v_cash := least(coalesce(new.total, 0), v_available);
        v_credit := coalesce(new.total, 0) - v_cash;

        if v_credit > 0 and new.customer_id is null then
          raise exception
            'refund exceeds the amount collected on the invoice (collected %, already refunded %, this return %) and the return has no customer',
            coalesce(v_paid, 0), coalesce(v_refunded, 0), coalesce(new.total, 0)
            using errcode = '23514',
                  hint = 'Register a customer on the invoice so the rest can be credited, or reduce the returned quantity.';
        end if;
      else
        -- مرتجع مستقل: مفيش فاتورة يتقاس عليها، فالفلوس كلها كاش من الدرج
        -- (بعميل أو من غيره) ومفيش رصيد بيتحرك.
        if new.refund_method = 'cash' then
          -- الكاش بيخرج من الدرج، والدرج بيخص شخص ووردية: لازم وردية مفتوحة
          -- لصاحب الحركة نفسها (اللي هيتسجل في cash_transactions.recorded_by).
          if public.cash_open_shift_id(
               new.company_id, coalesce(new.created_by, auth.uid())
             ) is null then
            raise exception 'standalone cash refund needs an open shift'
              using errcode = '23514',
                    hint = 'افتح وردية الأول، والاسترداد النقدي هيتسجل عليها.';
          end if;

          v_cash := coalesce(new.total, 0);
          v_credit := 0;
        else
          raise exception
            'a standalone return is credited to the customer balance only'
            using errcode = '23514',
                  hint = 'المرتجع بدون فاتورة يُضاف رصيدًا فقط.';
        end if;
      end if;
    elsif new.refund_method = 'credit_note' then
      -- "خصم من الرصيد": على المرتجع المستقل ده محتاج عميل (الفحص فوق).
      v_cash := 0;
      v_credit := coalesce(new.total, 0);
    else
      -- "بدون استرداد": goods come back, no money and no credit move.
      v_cash := 0;
      v_credit := 0;
    end if;

    new.cash_refund_amount := v_cash;
    new.credit_amount := v_credit;

    -- ------------------------------------------------------------------
    -- Stock comes back at the cost it left with
    -- ------------------------------------------------------------------
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      v_unit_cost := null;

      -- The weighted cost the goods left with on the original invoice, so the
      -- profit report reverses the same cost it charged.
      if new.sale_id is not null then
        select case
                 when sum(abs(sm.quantity)) > 0
                 then sum(abs(sm.quantity) * coalesce(sm.unit_cost, 0))
                      / sum(abs(sm.quantity))
                 else null
               end
          into v_unit_cost
          from public.stock_movements sm
         where sm.reference_type = 'sale'
           and sm.reference_id = new.sale_id
           and sm.movement_type = 'sale_out'
           and sm.product_id = v_item.product_id;
      end if;

      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity, unit_cost,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'return_in', v_item.quantity * v_factor, v_unit_cost,
        'sale_return', new.id, new.created_by
      );
    end loop;

    -- Only the credited part touches the balance: the cash part already left
    -- the drawer and does not reduce what the customer owes.
    if v_credit > 0 and new.customer_id is not null then
      update public.customers
         set balance = balance - v_credit
       where id = new.customer_id
         and company_id = new.company_id;
    end if;

    new.confirmed_at := coalesce(new.confirmed_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'cancelled' then
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      -- Negative: taking stock back out when the return is cancelled.
      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'sale_out', -(v_item.quantity * v_factor),
        'sale_return_cancel', new.id, new.created_by
      );
    end loop;

    -- The cash part is reversed by trg_cash_reverse_return_cancel; the credited
    -- part goes back on the balance here.
    if coalesce(old.credit_amount, 0) > 0 and old.customer_id is not null then
      update public.customers
         set balance = balance + old.credit_amount
       where id = old.customer_id
         and company_id = old.company_id;
    end if;

    new.cancelled_at := coalesce(new.cancelled_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'confirmed' then
    if new.total != old.total
       or new.sale_id != old.sale_id
       or new.branch_id != old.branch_id
       or new.refund_method != old.refund_method
       or new.customer_id is distinct from old.customer_id
    then
      raise exception 'Cannot modify a confirmed return except notes'
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$;

-- md5(prosrc) على الحي: 8b9d737163cbb439d81baec445bee0d0
