-- ============================================================================
-- 202612120033_guard_purchases_paid_amount_bypass.sql
--
-- إضافة مفتاح إصلاح لحارس `paid_amount`، بنفس نمط حارس الوردية
-- (`hesaby.cash_shift_guard = 'off'`):
--
--   select set_config('hesaby.paid_amount_guard', 'off', true);
--   -- الإصلاح هنا
--   select set_config('hesaby.paid_amount_guard', 'on', true);
--
-- المفتاح بيوقف القاعدتين مع بعض (التجميد بعد التأكيد، والتحقق عند التأكيد)
-- ولنفس الـtransaction بس. الافتراضي 'on'.
--
-- استخدامه الوحيد: تصحيح تاريخي متعمَّد لـ`purchases.paid_amount` على فواتير
-- مؤكدة (زي الـ8 فواتير اللي فيها دفعات مسجلة والهيدر بيقول 0). مفيش أي
-- تغيير في القواعد نفسها ولا في الداتا — الدالة معاد تعريفها بنفس المنطق
-- + سطر واحد في الأول.
--
-- create or replace فقط، والتريجر موجود بالفعل فمش محتاج إعادة إنشاء.
-- ============================================================================

create or replace function public.guard_purchases_paid_amount()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_count int;
  v_sum   numeric(15,4);
begin
  -- إصلاح متعمَّد: الحارس بيقف لنفس الـtransaction بس.
  if coalesce(current_setting('hesaby.paid_amount_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- 1) المدفوع مقفول بعد ما الفاتورة تخرج من draft.
  if new.paid_amount is distinct from old.paid_amount
     and old.status <> 'draft' then
    raise exception using
      errcode = 'P0001',
      message = 'paid_amount_locked',
      detail  = format('Purchase %s is %s; paid_amount cannot change from %s to %s.',
                       old.id, old.status, old.paid_amount, new.paid_amount),
      hint    = 'سجّل دفعة مورد بدل ما تعدّل المبلغ.';
  end if;

  -- 2) التحقق عند التأكيد.
  if old.status = 'draft' and new.status = 'confirmed' then
    select count(*), coalesce(sum(sp.amount), 0)
      into v_count, v_sum
      from public.supplier_payments sp
     where sp.purchase_id = new.id;

    if v_count > 0 then
      if coalesce(new.paid_amount, 0) = 0 then
        raise exception using
          errcode = 'P0001',
          message = 'paid_amount_mismatch',
          detail  = format('Purchase %s has %s supplier payment(s) totalling %s but paid_amount is 0.',
                           new.id, v_count, v_sum),
          hint    = 'الفاتورة عليها دفعة مسجلة، المدفوع لازم يطابقها.';
      end if;

      if round(coalesce(new.paid_amount, 0), 4) <> round(v_sum, 4) then
        raise exception using
          errcode = 'P0001',
          message = 'paid_amount_mismatch',
          detail  = format('Purchase %s has supplier payments totalling %s but paid_amount is %s.',
                           new.id, v_sum, new.paid_amount),
          hint    = 'الفاتورة عليها دفعة مسجلة، المدفوع لازم يطابقها.';
      end if;
    end if;
  end if;

  return new;
end;
$function$;

comment on function public.guard_purchases_paid_amount() is
  'BEFORE UPDATE on purchases: paid_amount is frozen once the purchase leaves
   draft, and a draft -> confirmed transition must agree with the supplier
   payments recorded against the invoice. A deliberate repair can stand the
   guard down for its own transaction with hesaby.paid_amount_guard = off.';
