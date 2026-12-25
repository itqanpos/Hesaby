-- ============================================================================
-- rollback: 202612253800_purchase_confirm_single_cash_writer
--
-- **تحذير صريح:** الرجوع ده بيرجّع السلوك القديم اللي بيخصم النقدية مرتين
-- (حركة `purchase` من الدالة + حركة `supplier_payment` من تريجر الدفعة)،
-- وقيد الفاتورة بيرجع يخصم 1101 بدل ما يحمّله على 2201. يعني العيب اللي
-- اتصلح في 202612253800 بيرجع بالكامل.
--
-- بيستخدم بس لو الميجريشن نفسه كسر حاجة أكبر من العيب ده. ولو حارس الرصيد
-- (202612253700) شغال، الخزنة مش هتنزل سالب — بس التخصيم المزدوج هيرجع
-- ويترفض عند الحد، يعني الاعتماد هيفشل بدل ما يخصم مرتين.
--
-- بيرجّع الجسم الحي بالحرف + تريجر الدفعة.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.apply_purchase_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_item      record;
  v_has_items boolean;
  v_factor    numeric;
  v_account_id uuid;
begin
  if new.status <> old.status then
    -- ⬇️ عند التأكيد (draft -> confirmed)
    if old.status = 'draft' and new.status = 'confirmed' then
      select exists (
        select 1 from public.purchase_items where purchase_id = old.id
      ) into v_has_items;

      if not v_has_items then
        raise exception
          'Cannot confirm purchase % without items', old.id
          using errcode = 'check_violation';
      end if;

      -- 1. إضافة المخزون
      for v_item in
        select product_id, quantity, unit_cost, unit_id
          from public.purchase_items
         where purchase_id = old.id
      loop
        v_factor := public.unit_conversion_factor(
          v_item.product_id, v_item.unit_id
        );

        insert into public.stock_movements (
          company_id, branch_id, product_id,
          movement_type, quantity, unit_cost,
          reference_type, reference_id, created_by
        ) values (
          new.company_id,
          new.branch_id,
          v_item.product_id,
          'purchase_in',
          v_item.quantity * v_factor,
          v_item.unit_cost / v_factor,
          'purchase',
          new.id,
          auth.uid()
        );
      end loop;

      -- 2. خصم المبلغ من الخزنة — إلا لو الفاتورة ليها صف دفعة مورد:
      --    الدفعة نفسها بتكتب حركة كاش من trg_cash_from_supplier_payment،
      --    فكتابة حركة تانية هنا بتخصم نفس الفلوس مرتين.
      if new.paid_amount > 0 and not exists (
        select 1 from public.supplier_payments sp where sp.purchase_id = new.id
      ) then
        -- إيجاد حساب الخزنة المناسب (كاش / بنك / بطاقة ...)
        -- حساب الخزنة الرئيسية للكاش، مش «أول حساب بالنوع»: النوع الواحد
        -- ممكن يكون عليه أكتر من حساب (حساب فرع + حسابات عهد مندوبين)،
        -- و`limit 1` من غير `order by` كان ممكن يقع على حساب عهدة مندوب.
        v_account_id := null;
        if new.payment_method = 'cash' then
          select t.cash_account_id into v_account_id
            from public.treasuries t
           where t.company_id = new.company_id
             and t.kind = 'main'
           order by t.created_at, t.id
           limit 1;
        end if;

        if v_account_id is null then
          select id into v_account_id
          from public.cash_accounts
          where company_id = new.company_id
            and type = case
              when new.payment_method = 'cash' then 'cash'
              when new.payment_method = 'card' then 'card'
              when new.payment_method = 'bank_transfer' then 'bank'
              when new.payment_method = 'instapay' then 'instapay'
              else 'other' end
          order by created_at, id
          limit 1;
        end if;

        if v_account_id is not null then
          -- ⬇️ تم تصحيح source_id و recorded_by
          insert into public.cash_transactions (
            company_id, branch_id, account_id, direction,
            amount, source_type, source_id, recorded_by, notes
          ) values (
            new.company_id,
            new.branch_id,
            v_account_id,
            'out',  -- صادر
            new.paid_amount,
            'purchase', -- نوع الحركة
            new.id, -- source_id (رقم الفاتورة)
            auth.uid(),
            'دفعة مشتريات - فاتورة ' || coalesce(new.invoice_number, new.id::text)
          );
        end if;
      end if;

      new.confirmed_at := now();
      new.cancelled_at := null;
      return new;
    end if;

    -- ⬇️ عند الإلغاء (draft -> cancelled) - لا يحدث شيء سوى تحديث التاريخ
    if old.status = 'draft' and new.status = 'cancelled' then
      new.cancelled_at := now();
      return new;
    end if;

    -- ⬇️ عند الإلغاء (confirmed -> cancelled) - عكس كل شيء
    if old.status = 'confirmed' and new.status = 'cancelled' then
      -- 1. عكس المخزون (خصم الكميات التي أُضيفت)
      for v_item in
        select product_id, quantity, unit_cost, unit_id
          from public.purchase_items
         where purchase_id = old.id
      loop
        v_factor := public.unit_conversion_factor(
          v_item.product_id, v_item.unit_id
        );

        insert into public.stock_movements (
          company_id, branch_id, product_id,
          movement_type, quantity, unit_cost,
          reference_type, reference_id, created_by
        ) values (
          new.company_id,
          new.branch_id,
          v_item.product_id,
          'sale_out',
          -(v_item.quantity * v_factor),
          v_item.unit_cost / v_factor,
          'purchase',
          new.id,
          auth.uid()
        );
      end loop;

      -- 2. إعادة المبلغ المدفوع للخزنة — بنفس الشرط: لو الفلوس خرجت من
      --    حركة دفعة المورد، إلغاء الدفعة هو اللي بيرجّعها، مش هنا.
      if new.paid_amount > 0 and not exists (
        select 1 from public.supplier_payments sp where sp.purchase_id = new.id
      ) then
        -- حساب الخزنة الرئيسية للكاش، مش «أول حساب بالنوع»: النوع الواحد
        -- ممكن يكون عليه أكتر من حساب (حساب فرع + حسابات عهد مندوبين)،
        -- و`limit 1` من غير `order by` كان ممكن يقع على حساب عهدة مندوب.
        v_account_id := null;
        if new.payment_method = 'cash' then
          select t.cash_account_id into v_account_id
            from public.treasuries t
           where t.company_id = new.company_id
             and t.kind = 'main'
           order by t.created_at, t.id
           limit 1;
        end if;

        if v_account_id is null then
          select id into v_account_id
          from public.cash_accounts
          where company_id = new.company_id
            and type = case
              when new.payment_method = 'cash' then 'cash'
              when new.payment_method = 'card' then 'card'
              when new.payment_method = 'bank_transfer' then 'bank'
              when new.payment_method = 'instapay' then 'instapay'
              else 'other' end
          order by created_at, id
          limit 1;
        end if;

        if v_account_id is not null then
          -- ⬇️ تم تصحيح source_id و recorded_by
          insert into public.cash_transactions (
            company_id, branch_id, account_id, direction,
            amount, source_type, source_id, recorded_by, notes
          ) values (
            new.company_id,
            new.branch_id,
            v_account_id,
            'in', -- وارد
            new.paid_amount,
            'purchase_return', -- نوع الحركة
            new.id, -- source_id
            auth.uid(),
            'استرداد مشتريات ملغاة - فاتورة ' || coalesce(new.invoice_number, new.id::text)
          );
        end if;
      end if;

      new.cancelled_at := now();
      return new;
    end if;

    raise exception
      'Invalid purchase status transition: % -> %', old.status, new.status
      using errcode = 'check_violation';
  end if;

  -- منع التعديل على الفواتير المؤكدة
  if old.status <> 'draft' then
    if (new.subtotal      is distinct from old.subtotal)
       or (new.discount      is distinct from old.discount)
       or (new.tax_amount    is distinct from old.tax_amount)
       or (new.total         is distinct from old.total)
       or (new.branch_id     is distinct from old.branch_id)
       or (new.supplier_id   is distinct from old.supplier_id)
       or (new.purchase_date is distinct from old.purchase_date)
       or (new.invoice_number is distinct from old.invoice_number)
    then
      raise exception
        'Cannot modify a % purchase except notes', old.status
        using errcode = 'check_violation';
    end if;
    return new;
  end if;

  new.total := new.subtotal - new.discount + new.tax_amount;
  return new;
end;
$function$;

create trigger trg_purchases_payment_on_confirm
  after update on public.purchases
  for each row
  execute function public.purchases_payment_on_confirm();

commit;
