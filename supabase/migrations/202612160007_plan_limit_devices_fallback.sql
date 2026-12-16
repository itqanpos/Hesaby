-- 007: حد الباقة يحل محل NULL في companies (استثناء الشركة يكسب لو موجود)
begin;

create or replace function public.company_plan_limit(p_company_id uuid, p_kind text)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
           case p_kind
             when 'users'    then c.max_users
             when 'branches' then c.max_branches
             when 'reps'     then c.max_reps
             when 'products' then c.max_products
             when 'devices'  then c.max_devices
           end,
           case p_kind
             when 'users'    then sp.max_users
             when 'branches' then sp.max_branches
             when 'reps'     then sp.max_reps
             when 'products' then sp.max_products
             when 'devices'  then sp.max_devices
           end
         )
    from public.companies c
    left join lateral (
      select s.*
        from public.subscription_plans s
       where s.id::text = c.plan_id
          or s.name    = c.plan_id
          or s.tier    = c.plan_id
       order by (s.id::text = c.plan_id or s.name = c.plan_id) desc,
                s.is_active desc,
                s.sort_order asc
       limit 1
    ) sp on true
   where c.id = p_company_id;
$$;

commit;
