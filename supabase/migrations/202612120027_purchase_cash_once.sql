-- 202612120027_purchase_cash_once.sql
--
-- فاتورة شراء مدفوعة عند الإنشاء كانت بتخصم من الخزنة مرتين: حركة من
-- trg_cash_from_supplier_payment (على صف supplier_payments) وحركة تانية من
-- apply_purchase_status_change (source_type='purchase'). النتيجة في تقرير
-- الخزنة: صادر 7,668 بدل 3,974، وفي كشف المورد الرصيد صح لأن الدفعة واحدة.
--
-- التعديل: في الدالة، حركة الكاش بتتكتب بس لو الفاتورة ملهاش صف دفعة مورد.
-- والحركة العكسية عند الإلغاء بنفس الشرط، عشان ما نرجّعش مبلغ ما اتخصمش.
--
-- الأساس: نص production الحقيقي من pg_get_functiondef. التغيير سطرين شرط بس.
-- تريجر الدفعة ما اتغيّرش — هو اللي بيسجل المستند.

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
        select id into v_account_id
        from public.cash_accounts
        where company_id = new.company_id
          and type = case 
            when new.payment_method = 'cash' then 'cash'
            when new.payment_method = 'card' then 'card'
            when new.payment_method = 'bank_transfer' then 'bank'
            when new.payment_method = 'instapay' then 'instapay'
            else 'other' end
        limit 1;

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
        select id into v_account_id
        from public.cash_accounts
        where company_id = new.company_id
          and type = case 
            when new.payment_method = 'cash' then 'cash'
            when new.payment_method = 'card' then 'card'
            when new.payment_method = 'bank_transfer' then 'bank'
            when new.payment_method = 'instapay' then 'instapay'
            else 'other' end
        limit 1;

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
$function$

