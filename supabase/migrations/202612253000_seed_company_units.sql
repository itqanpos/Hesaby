-- ============================================================================
-- 202612253000_seed_company_units.sql
--
-- **عيب بوابة إطلاق (طارق، 2026-12-25):** الشركة الجديدة بتبدأ بـ**صفر وحدات
-- قياس**، وفورم إضافة صنف بيرفض الحفظ بـ«الرجاء اختيار الوحدة» ومفيش أي لينك
-- يوديه يعمل وحدة. يعني أول مستخدم مش قادر يحفظ أول صنف.
--
-- السبب: `create_my_company` بتنشئ الشركة والعضوية والفرع الافتراضي بس —
-- مفيش وحدات. الوحدات كانت بتتزرع في الديمو بس (`hesaby_reset_demo`).
--
-- الحل: وحدات أساسية لأي شركة جديدة، بنفس نمط `seed_cash_for_company`
-- (دالة + تريجر `zz_` على إدخال الشركة). **مفيش أي تغيير على شركة موجودة.**
-- ============================================================================

begin;

create or replace function public.seed_company_units(p_company_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_inserted int := 0;
begin
  insert into public.units (company_id, name, symbol)
  select p_company_id, u.name, u.symbol
    from (values
      ('قطعة',  'قطعة'),
      ('كيلو',  'كجم'),
      ('لتر',   'لتر'),
      ('علبة',  'علبة'),
      ('كرتونة','كرتونة')
    ) as u(name, symbol)
   where not exists (
     select 1 from public.units x
      where x.company_id = p_company_id
        and x.name = u.name
   );

  get diagnostics v_inserted = row_count;
  return v_inserted;
end;
$function$;

revoke all on function public.seed_company_units(uuid) from anon, authenticated, public;

create or replace function public.zz_seed_company_units_on_company()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  perform public.seed_company_units(new.id);
  return null;
end;
$function$;

revoke all on function public.zz_seed_company_units_on_company() from anon, authenticated, public;

drop trigger if exists zz_seed_company_units_on_company on public.companies;

create trigger zz_seed_company_units_on_company
  after insert on public.companies
  for each row execute function public.zz_seed_company_units_on_company();

commit;
