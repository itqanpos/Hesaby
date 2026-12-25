-- rollback لـ 202612252300 — بيرجّع `_custody_main_treasury` للنسخة اللي قبلها
-- (من غير `order by`). الـACL زي ما هو.
begin;

CREATE OR REPLACE FUNCTION public._custody_main_treasury(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_id uuid;
begin
  select id into v_id from treasuries where company_id = p_company_id and kind='main' limit 1;
  if v_id is null then raise exception 'No main treasury for company %', p_company_id; end if;
  return v_id;
end $function$;

commit;
