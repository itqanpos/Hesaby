begin;

do $guard$
begin
  if exists (select 1 from public.companies where plan_id like 'shop_plus%') then
    raise exception 'rollback: فيه شركة متعيّنة على «المحل بلس» — رجّعها لباقة تانية الأول';
  end if;
end
$guard$;

alter table public.companies drop constraint if exists companies_plan_id_valid;
alter table public.companies
  add constraint companies_plan_id_valid
  check (
    plan_id is null
    or plan_id = any (array[
         'basic', 'pro', 'shop', 'merchant', 'distributor', 'chains', 'lifetime'
       ])
  );

delete from public.subscription_plans
 where code in ('shop_plus_monthly', 'shop_plus_yearly', 'shop_plus_lifetime');

notify pgrst, 'reload schema';
commit;
