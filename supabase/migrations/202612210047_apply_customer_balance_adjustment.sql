-- 202612210047_apply_customer_balance_adjustment.sql
-- ٣-ب فرق تعليقات — apply_customer_balance_adjustment()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.apply_customer_balance_adjustment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_current_balance numeric(15,4);
  v_new_balance     numeric(15,4);
begin
  select balance
    into v_current_balance
    from public.customers
   where id = new.customer_id
   for update;

  if not found then
    raise exception 'Customer % not found', new.customer_id
      using errcode = '23503';
  end if;

  v_new_balance := v_current_balance + new.amount;

  update public.customers
     set balance = v_new_balance
   where id = new.customer_id;

  return new;
end;
$function$;

-- md5(prosrc) على الحي: a4924c413bb09792d112664de3384af7
