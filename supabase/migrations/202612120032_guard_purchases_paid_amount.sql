-- ============================================================================
-- 202612120032_guard_purchases_paid_amount.sql
--
-- المشكلة اللي ظهرت في PUR-2026-0008: فاتورة اتأكدت بـpaid_amount = 0 وفيه
-- فلوس المفروض تكون خرجت من الدرج، فالمورد فضل مستحق والدرج ما نقصش.
--
-- التطبيق بيكتب الهيدر بـpaid_amount = 0 (عشان CHECK `paid_amount <= total`
-- ميضربش قبل ما البنود تتسجل)، وبعدها بيحدّث `paid_amount` ويعمل صف
-- `supplier_payments` — وده كله لسه على draft. لو أي خطوة بعد كده فشلت،
-- الفاتورة بتتأكد وهي بتقول «مدفوع 0».
--
-- الحل: قاعدتين على `purchases` قبل أي UPDATE:
--
--   1) `paid_amount` مقفول بعد التأكيد. أي تغيير بعد ما الحالة تخرج من draft
--      بيترفض بـ`paid_amount_locked`. التعديل في draft حر زي ما هو.
--
--   2) عند التأكيد (draft → confirmed) المدفوع لازم يطابق دفعات المورد:
--      * فيه صفوف دفعة و`paid_amount = 0`  → رفض `paid_amount_mismatch`
--      * فيه صفوف دفعة والمجموع مختلف        → رفض `paid_amount_mismatch`
--      * مفيش صفوف دفعة و`paid_amount > 0`   → مسموح (المسار الحالي بيكتب
--        حركة الكاش بنفسه عند التأكيد — سلوك مقصود لحد المرحلة 2)
--      * مفيش صفوف دفعة و`paid_amount = 0`   → مسموح (فاتورة آجلة)
--
-- التريجر بيشتغل قبل `trg_purchases_apply_status_change` (اسمه `aa_...`)،
-- فلو رفض، مفيش مخزون ولا كاش اتحرك. مفيش أي تغيير في الداتا نفسها.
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
   payments recorded against the invoice.';

drop trigger if exists aa_guard_purchases_paid_amount on public.purchases;

create trigger aa_guard_purchases_paid_amount
before update on public.purchases
for each row
execute function public.guard_purchases_paid_amount();
