-- 202612210048_check_product_unit_not_base.sql
-- ٣-ب فرق تعليقات — check_product_unit_not_base()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.check_product_unit_not_base()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_default_unit_id uuid;
begin
  select default_unit_id into v_default_unit_id
    from public.products
   where id = new.product_id;

  if v_default_unit_id is null then
    return new;
  end if;

  if v_default_unit_id = new.unit_id then
    raise exception
      'The base unit of product % cannot also appear in product_units.',
      new.product_id
      using errcode = 'check_violation';
  end if;

  return new;
end;
$function$;

-- md5(prosrc) على الحي: a18752d52d6f3cfce9c9ad69d2411071
