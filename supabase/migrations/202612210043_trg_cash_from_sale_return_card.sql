-- 202612210043_trg_cash_from_sale_return_card.sql
-- ٣ منطقها مختلف — trg_cash_from_sale_return_card()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_return_card()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_total    numeric(15,4) := 0;
  v_account  uuid;
  v_category uuid;
begin
  if new.refund_method is distinct from 'card' then
    return null;
  end if;

  if exists (
    select 1 from public.cash_transactions where sale_return_id = new.id
  ) then
    return null;
  end if;

  v_total := coalesce(new.cash_refund_amount, 0);

  if v_total <= 0 then
    return null;
  end if;

  v_account := public.cash_ensure_account(new.company_id, 'card');
  if v_account is null then
    raise exception using
      errcode = 'P0001',
      message = 'card_account_missing',
      detail  = format('No card account for company %s.', new.company_id),
      hint    = 'اعمل حساب بطاقة من الخزنة قبل استرداد مبلغ بالبطاقة.';
  end if;

  v_category := public.cash_category_id(new.company_id, 'استرداد بالبطاقة');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by,
    sale_return_id, transaction_date
  ) values (
    new.company_id,
    v_account,
    v_category,
    'out',
    v_total,
    'sale_return',
    new.id,
    'استرداد بالبطاقة لمرتجع',
    'مرتجع بالبطاقة',
    coalesce(new.created_by, auth.uid()),
    new.id,
    now()
  );

  return null;
end;
$function$;

-- md5(prosrc) على الحي: 0a8211dc8f386e02faacbff4ce515ecf
