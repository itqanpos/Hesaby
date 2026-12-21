-- 202612210040_apply_sale_return_balance_on_insert.sql
-- ٣ منطقها مختلف — apply_sale_return_balance_on_insert()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.apply_sale_return_balance_on_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.customer_id is null then
    return new;
  end if;

  if new.status = 'confirmed'
     and new.refund_method = 'credit_note'
     and new.total > 0 then
    update public.customers
       set balance = balance - new.total
     where id = new.customer_id
       and company_id = new.company_id;
  end if;

  return new;
end;
$function$;

-- md5(prosrc) على الحي: a543be07f6708b97d0b79e51fcaff905
