begin;
create or replace function public.plan_limit_unit(p_kind text, p_n integer)
returns text
language sql
immutable
as $$
  select case
           when p_n is null then null
           when p_n = 1 then case p_kind
             when 'users' then 'مستخدم واحد'   when 'branches' then 'فرع واحد'
             when 'reps'  then 'مندوب واحد'    when 'products' then 'منتج واحد'
             when 'devices' then 'جهاز واحد' end
           when p_n between 2 and 10 then p_n || ' ' || case p_kind
             when 'users' then 'مستخدمين'       when 'branches' then 'فروع'
             when 'reps'  then 'مناديب'         when 'products' then 'منتجات'
             when 'devices' then 'أجهزة' end
           when p_n between 11 and 99 then p_n || ' ' || case p_kind
             when 'users' then 'مستخدمًا'       when 'branches' then 'فرعًا'
             when 'reps'  then 'مندوبًا'        when 'products' then 'منتجًا'
             when 'devices' then 'جهازًا' end
           else p_n || ' ' || case p_kind
             when 'users' then 'مستخدم'         when 'branches' then 'فرع'
             when 'reps'  then 'مندوب'          when 'products' then 'منتج'
             when 'devices' then 'جهاز' end
         end;
$$;

create or replace function public.plan_limit_message(
  p_company_id uuid,
  p_kind       text,
  p_limit      integer,
  p_usage      integer
)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_col       text;
  v_unit      text;
  v_unit_one  text;
  v_plan      text;
  v_plan_id   uuid;
  v_prefix    text;
  v_next_plan text;
  v_next_lim  integer;
  v_head      text;
  v_tail      text;
begin
  v_col := case p_kind
             when 'users' then 'max_users'   when 'branches' then 'max_branches'
             when 'reps'  then 'max_reps'    when 'products' then 'max_products'
             when 'devices' then 'max_devices'
           end;
  v_unit := case p_kind
              when 'users' then 'مستخدمين' when 'branches' then 'فروع'
              when 'reps'  then 'مناديب'   when 'products' then 'منتجات'
              when 'devices' then 'أجهزة'
            end;
  v_unit_one := case p_kind
                  when 'users' then 'مستخدمًا' when 'branches' then 'فرعًا'
                  when 'reps'  then 'مندوبًا'  when 'products' then 'منتجًا'
                  when 'devices' then 'جهازًا'
                end;

  select sp.id, split_part(sp.label, ' — ', 1)
    into v_plan_id, v_plan
    from public.companies c
    join public.subscription_plans sp
      on (sp.id::text = c.plan_id or sp.name = c.plan_id)
   where c.id = p_company_id
   limit 1;

  if v_plan_id is null then
    select sp.id, split_part(sp.label, ' — ', 1)
      into v_plan_id, v_plan
      from public.companies c
      join public.subscription_plans sp on (sp.tier = c.plan_id)
     where c.id = p_company_id
       and sp.is_active
     order by sp.sort_order asc
     limit 1;
  end if;

  v_prefix := case when v_plan is null then 'الباقة الحالية' else 'باقة ' || v_plan end;

  select split_part(sp.label, ' — ', 1),
         (to_jsonb(sp) ->> v_col)::int
    into v_next_plan, v_next_lim
    from public.subscription_plans sp
   where sp.is_active
     and (v_plan_id is null or sp.id <> v_plan_id)
     and (to_jsonb(sp) ->> v_col) is not null
     and (to_jsonb(sp) ->> v_col)::int > greatest(p_limit, p_usage)
   order by (to_jsonb(sp) ->> v_col)::int asc,
            case when sp.duration_days = 30 then 0 else 1 end,
            sp.sort_order asc
   limit 1;

  if p_limit = 0 then
    v_head := format('%s لا تشمل %s.', v_prefix, v_unit);
  else
    v_head := format('%s تسمح بحد أقصى %s، ولديك %s بالفعل.',
                     v_prefix,
                     public.plan_limit_unit(p_kind, p_limit),
                     p_usage);
  end if;

  if v_next_plan is not null then
    v_tail := format(' الترقية إلى %s ترفع الحد إلى %s',
                     v_next_plan,
                     public.plan_limit_unit(p_kind, v_next_lim));
    if p_limit > 0 then
      v_tail := v_tail || format('، أو احذف %s لتوفير مكان.', v_unit_one);
    else
      v_tail := v_tail || '.';
    end if;
  elsif p_limit > 0 then
    v_tail := format(' احذف %s لتوفير مكان.', v_unit_one);
  else
    v_tail := '';
  end if;

  return v_head || v_tail;
end;
$$;

commit;
