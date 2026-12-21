-- 202612210028_trg_cash_from_customer_payment.sql
-- ٣ منطقها مختلف — trg_cash_from_customer_payment()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.trg_cash_from_customer_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_type        text;
  v_treasury_id uuid;
  v_account_id  uuid;
  v_category_id uuid;
begin
  -- تحصيل بواسطة مندوب عهدة: الحركة تروح على خزنة المندوب، مش الرئيسية.
  if new.sales_rep_id is not null then
    select treasury_id into v_treasury_id
      from public.sales_reps
     where id = new.sales_rep_id
       and rep_type = 'custody'
       and is_active = true;
  end if;

  v_type := public.cash_method_to_account_type(coalesce(new.method, 'cash'));
  v_account_id := public.cash_default_account_id(new.company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = v_type || '_account_missing',
      detail  = format(
        'الدفعة بطريقة %s محتاجة حساب خزنة من نوع %s، والشركة %s ماعندهاش حساب بالشكل ده.',
        coalesce(new.method, 'cash'), v_type, new.company_id
      ),
      hint    = 'شغّل ensure_cash_accounts للشركة، أو أضف حساب خزنة من النوع ده من شاشة الخزنة.';
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'دفعة عميل');

  insert into public.cash_transactions (
    company_id, account_id, treasury_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by, transaction_date
  ) values (
    new.company_id,
    v_account_id,
    v_treasury_id,
    v_category_id,
    'in',
    new.amount,
    'customer_payment',
    new.id,
    coalesce(new.reference, new.id::text),
    'تحصيل من عميل' ||
      case when v_treasury_id is not null then ' (عهدة مندوب)' else '' end,
    coalesce(new.created_by, auth.uid()),
    now()
  );

  return new;
end;
$function$;

-- md5(prosrc) على الحي: 110abbf3da353353360049b036592970
