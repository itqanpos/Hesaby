-- ============================================================================
-- rollback: 202612252100_cash_treasury_attribution.sql
--
-- (١) بيرجّع التريجر لتعريفه قبل الإصلاح (النسخة اللي كانت على الحي).
-- (٢) بيرجّع `treasury_id` بالحرف لكل صف من النسخة الاحتياطية.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.cash_transactions_default_treasury()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.treasury_id is not null then
    return new;
  end if;

  select t.id
    into new.treasury_id
    from public.treasuries t
   where t.company_id = new.company_id
     and t.kind = 'main'
     and t.is_active
     and t.branch_id is null
   order by t.created_at, t.id
   limit 1;

  if new.treasury_id is null and new.branch_id is not null then
    select t.id
      into new.treasury_id
      from public.treasuries t
     where t.company_id = new.company_id
       and t.kind = 'main'
       and t.is_active
       and t.branch_id = new.branch_id
     order by t.created_at, t.id
     limit 1;
  end if;

  if new.treasury_id is null then
    select t.id
      into new.treasury_id
      from public.treasuries t
     where t.company_id = new.company_id
       and t.kind = 'main'
       and t.is_active
     order by t.created_at, t.id
     limit 1;
  end if;

  return new;
end;
$function$
;

-- (٢) رجوع البيانات
do $do$
begin
  if to_regclass('public.cash_treasury_attribution_backup_20261225') is null then
    raise exception 'BACKUP_MISSING: cash_treasury_attribution_backup_20261225 مش موجود — رجوع البيانات مش ممكن';
  end if;
end;
$do$;

update public.cash_transactions ct
   set treasury_id = b.treasury_id
  from public.cash_treasury_attribution_backup_20261225 b
 where ct.id = b.id;

commit;
