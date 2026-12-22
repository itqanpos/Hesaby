-- ============================================================================
-- 202612220001_rep_customer_assignment_and_visit_plan.sql
--
-- 1) توزيع العملاء على المناديب: جدول ربط (العميل الواحد لأكتر من مندوب).
-- 2) خطة الأسبوع: يوم أسبوع لكل (عميل، مندوب)، والخطة اليومية تتولّد منه.
-- 3) شاشة «الزيارات» في حسابي: دوال قراءة للشركة كلها، وإضافة للمدير.
--
-- ملاحظة: القاعدة الحيّة فيها `rep_visit_plan` من غير ما يكون في الريبو،
-- فالملف بينشئه بـ`if not exists` عشان أي قاعدة جديدة تطلع كاملة.
--
-- التشغيل: محمد / الـDB agent. بعد التنفيذ: notify pgrst, 'reload schema';
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) customer_reps — مين مسؤول عن العميل
-- ---------------------------------------------------------------------------
create table if not exists public.customer_reps (
    id uuid default gen_random_uuid() not null,
    company_id uuid not null,
    customer_id uuid not null,
    sales_rep_id uuid not null,
    visit_weekday smallint,
    created_by uuid,
    created_at timestamp with time zone default now() not null,
    updated_at timestamp with time zone default now() not null
);

alter table public.customer_reps drop constraint if exists customer_reps_pkey;
alter table public.customer_reps add constraint customer_reps_pkey primary key (id);

alter table public.customer_reps drop constraint if exists customer_reps_weekday_check;
alter table public.customer_reps add constraint customer_reps_weekday_check
    check (visit_weekday is null or (visit_weekday >= 0 and visit_weekday <= 6));

alter table public.customer_reps drop constraint if exists customer_reps_company_id_fkey;
alter table public.customer_reps add constraint customer_reps_company_id_fkey
    foreign key (company_id) references public.companies(id) on delete cascade;

alter table public.customer_reps drop constraint if exists customer_reps_customer_id_fkey;
alter table public.customer_reps add constraint customer_reps_customer_id_fkey
    foreign key (customer_id) references public.customers(id) on delete cascade;

alter table public.customer_reps drop constraint if exists customer_reps_sales_rep_id_fkey;
alter table public.customer_reps add constraint customer_reps_sales_rep_id_fkey
    foreign key (sales_rep_id) references public.sales_reps(id) on delete cascade;

-- عميل واحد ما يتكررش على نفس المندوب مرتين.
create unique index if not exists uniq_customer_reps_pair
    on public.customer_reps using btree (customer_id, sales_rep_id);
create index if not exists idx_customer_reps_rep
    on public.customer_reps using btree (company_id, sales_rep_id);
create index if not exists idx_customer_reps_customer
    on public.customer_reps using btree (company_id, customer_id);

comment on table public.customer_reps is
    'مين مسؤول عن العميل: صف لكل (عميل، مندوب). visit_weekday = يوم الأسبوع اللي العميل بيتزار فيه مع المندوب ده (0=الأحد … 6=السبت)، وnull = مفيش يوم محدد والخطة تلقائية.';

alter table public.customer_reps enable row level security;

drop policy if exists customer_reps_select on public.customer_reps;
create policy customer_reps_select on public.customer_reps
    for select to authenticated
    using (public.is_company_member(company_id));

drop policy if exists customer_reps_write on public.customer_reps;
create policy customer_reps_write on public.customer_reps
    for all to authenticated
    using (public.has_company_role(company_id, array['owner', 'admin', 'manager']))
    with check (public.has_company_role(company_id, array['owner', 'admin', 'manager']));

-- ---------------------------------------------------------------------------
-- 2) rep_visit_plan — موجود على الحي، وبننشئه هنا للأساس الجديد
-- ---------------------------------------------------------------------------
create table if not exists public.rep_visit_plan (
    id uuid default gen_random_uuid() not null,
    company_id uuid not null,
    sales_rep_id uuid not null,
    customer_id uuid not null,
    plan_date date default current_date not null,
    source text default 'auto'::text not null,
    status text default 'planned'::text not null,
    created_by uuid,
    created_at timestamp with time zone default now() not null,
    updated_at timestamp with time zone default now() not null
);

-- الفهرس الفريد اللي `on conflict (company_id, sales_rep_id, customer_id, plan_date)`
-- بيعتمد عليه. الجدول موجود على الحي وعنده قيد فريد بالفعل، فبننشئ الفهرس بس
-- لو مفيش فريد بنفس الأعمدة — عشان ما نكررش نفس الفهرس مرتين.
do $$
begin
  if not exists (
    select 1
      from pg_indexes
     where schemaname = 'public'
       and tablename = 'rep_visit_plan'
       and indexdef ilike '%unique%'
       and indexdef ilike '%(company_id, sales_rep_id, customer_id, plan_date)%'
  ) then
    create unique index uniq_rep_visit_plan_slot
        on public.rep_visit_plan using btree (company_id, sales_rep_id, customer_id, plan_date);
  end if;
end
$$;

create index if not exists idx_rep_visit_plan_day
    on public.rep_visit_plan using btree (company_id, plan_date, sales_rep_id);

alter table public.rep_visit_plan enable row level security;

drop policy if exists rep_visit_plan_select on public.rep_visit_plan;
create policy rep_visit_plan_select on public.rep_visit_plan
    for select to authenticated
    using (public.is_company_member(company_id));

-- ---------------------------------------------------------------------------
-- 3) ensure_rep_visit_plan — توليد خطة يوم واحد لمندوب
--
--    القاعدة (بقت بتخص المندوب):
--    • العميل المتوزّع على المندوب يظهر له هو بس.
--    • العميل اللي لسه ما اتوزّعش على حد يفضل يظهر لكل المناديب (زي الأول).
--    • لو للمندوب يوم أسبوع محدد مع العميل، يظهر في اليوم ده بس.
--    • غير كده: القاعدة القديمة (عليه رصيد أو ما اتزارش من 7 أيام).
--    • 20 عميل في اليوم كحد أقصى، الأهم أولًا.
-- ---------------------------------------------------------------------------
create or replace function public.ensure_rep_visit_plan(
    p_company_id uuid,
    p_sales_rep_id uuid,
    p_date date default current_date
)
returns integer
language plpgsql
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_date  date := coalesce(p_date, current_date);
  v_dow   smallint;
  v_count integer := 0;
begin
  v_dow := extract(dow from v_date)::smallint;

  insert into public.rep_visit_plan
    (company_id, sales_rep_id, customer_id, plan_date, source)
  select p_company_id, p_sales_rep_id, c.id, v_date, 'auto'
    from public.customers c
   where c.company_id = p_company_id
     and c.is_active = true
     -- العميل يخص المندوب، أو لسه مش متوزّع على حد
     and (
       exists (
         select 1 from public.customer_reps cr
          where cr.customer_id = c.id
            and cr.sales_rep_id = p_sales_rep_id
       )
       or not exists (
         select 1 from public.customer_reps cr2
          where cr2.customer_id = c.id
       )
     )
     -- يوم الأسبوع
     and (
       exists (
         select 1 from public.customer_reps cr3
          where cr3.customer_id = c.id
            and cr3.sales_rep_id = p_sales_rep_id
            and cr3.visit_weekday = v_dow
       )
       or (
         not exists (
           select 1 from public.customer_reps cr4
            where cr4.customer_id = c.id
              and cr4.sales_rep_id = p_sales_rep_id
              and cr4.visit_weekday is not null
         )
         and (
           coalesce(c.balance, 0) > 0
           or not exists (
             select 1 from public.sales_rep_visits v
              where v.company_id = c.company_id
                and v.sales_rep_id = p_sales_rep_id
                and v.customer_id = c.id
                and v.visit_date >= v_date - interval '7 days'
           )
         )
       )
     )
     and not exists (
       select 1 from public.sales_rep_visits v2
        where v2.company_id = c.company_id
          and v2.sales_rep_id = p_sales_rep_id
          and v2.customer_id = c.id
          and v2.visit_date::date = v_date
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = p_sales_rep_id
          and pl.customer_id = c.id
          and pl.plan_date = v_date
     )
   order by coalesce(c.balance, 0) desc, c.name
   limit 20
  on conflict do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

revoke all on function public.ensure_rep_visit_plan(uuid, uuid, date) from public, anon;
grant execute on function public.ensure_rep_visit_plan(uuid, uuid, date) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 4) get_rep_visit_plan — نفس الشكل، بس التوليد بقى من ensure_rep_visit_plan
-- ---------------------------------------------------------------------------
create or replace function public.get_rep_visit_plan(
    p_company_id uuid,
    p_sales_rep_id uuid,
    p_date date default current_date,
    p_lat numeric default null::numeric,
    p_lng numeric default null::numeric
)
returns table(
    plan_id uuid,
    customer_id uuid,
    customer_name text,
    phone text,
    balance numeric,
    last_visit_at timestamp with time zone,
    distance_km numeric,
    source text
)
language plpgsql
security definer
set search_path to 'public', 'auth', 'extensions'
as $function$
declare
  v_today date := coalesce(p_date, current_date);
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  perform public.ensure_rep_visit_plan(p_company_id, p_sales_rep_id, v_today);

  return query
  select pl.id,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         case
           when p_lat is not null and p_lng is not null
                and c.latitude is not null and c.longitude is not null
           then round((
             6371 * acos(
               least(1, greatest(-1,
                 sin(radians(c.latitude)) * sin(radians(p_lat))
                 + cos(radians(c.latitude)) * cos(radians(p_lat))
                 * cos(radians(c.longitude - p_lng))
               ))
             )
           )::numeric, 1)
           else null
         end as distance_km,
         pl.source
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    left join lateral (
      select max(v.visit_date) as last_visit_at
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
    ) lv on true
   where pl.company_id = p_company_id
     and pl.sales_rep_id = p_sales_rep_id
     and pl.plan_date = v_today
     and pl.status = 'planned'
   order by distance_km nulls last, coalesce(c.balance, 0) desc, c.name;
end;
$function$;

revoke all on function public.get_rep_visit_plan(uuid, uuid, date, numeric, numeric) from public, anon;
grant execute on function public.get_rep_visit_plan(uuid, uuid, date, numeric, numeric) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 5) get_rep_visit_followups — نفس الشكل، بس «محتاج زيارة» بقت تخص المندوب
-- ---------------------------------------------------------------------------
create or replace function public.get_rep_visit_followups(
    p_company_id uuid,
    p_sales_rep_id uuid,
    p_days integer default 7
)
returns table(
    kind text,
    customer_id uuid,
    customer_name text,
    phone text,
    balance numeric,
    last_visit_at timestamp with time zone,
    last_outcome text,
    plan_id uuid,
    plan_date date
)
language plpgsql
stable
security definer
set search_path to 'public', 'auth', 'extensions'
as $function$
declare
  v_days integer := greatest(1, coalesce(p_days, 7));
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  -- (أ) محتاجين زيارة
  select 'due'::text,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         null::uuid,
         null::date
    from public.customers c
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = c.company_id
         and v.sales_rep_id = p_sales_rep_id
         and v.customer_id = c.id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where c.company_id = p_company_id
     and c.is_active = true
     and (
       exists (
         select 1 from public.customer_reps cr
          where cr.customer_id = c.id
            and cr.sales_rep_id = p_sales_rep_id
       )
       or not exists (
         select 1 from public.customer_reps cr2
          where cr2.customer_id = c.id
       )
     )
     and (
       coalesce(c.balance, 0) > 0
       or lv.last_visit_at is null
       or lv.last_visit_at < now() - make_interval(days => v_days)
     )
     and not exists (
       select 1 from public.sales_rep_visits vt
        where vt.company_id = c.company_id
          and vt.sales_rep_id = p_sales_rep_id
          and vt.customer_id = c.id
          and vt.visit_date::date = current_date
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = p_sales_rep_id
          and pl.customer_id = c.id
          and pl.plan_date = current_date
          and pl.status = 'planned'
     )
   order by coalesce(c.balance, 0) desc, lv.last_visit_at nulls first
   limit 30;

  return query
  -- (ب) زيارات مخططة ما تمتش (آخر 14 يوم)
  select 'missed'::text,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         pl.id,
         pl.plan_date
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where pl.company_id = p_company_id
     and pl.sales_rep_id = p_sales_rep_id
     and pl.status = 'planned'
     and pl.plan_date < current_date
     and pl.plan_date >= current_date - 14
   order by pl.plan_date desc;
end;
$function$;

revoke all on function public.get_rep_visit_followups(uuid, uuid, integer) from public, anon;
grant execute on function public.get_rep_visit_followups(uuid, uuid, integer) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 6) add_rep_visit_plan — المدير يقدر يضيف لمندوب (source = 'manager')
-- ---------------------------------------------------------------------------
create or replace function public.add_rep_visit_plan(
    p_company_id uuid,
    p_sales_rep_id uuid,
    p_customer_id uuid,
    p_date date default current_date
)
returns uuid
language plpgsql
security definer
set search_path to 'public', 'auth', 'extensions'
as $function$
declare
  v_id     uuid;
  v_today  date := coalesce(p_date, current_date);
  v_source text;
begin
  if exists (
    select 1 from public.sales_reps sr
     where sr.id = p_sales_rep_id
       and sr.company_id = p_company_id
       and sr.user_id = auth.uid()
       and sr.is_active = true
  ) then
    v_source := 'rep';
  elsif public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    v_source := 'manager';
  else
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  insert into public.rep_visit_plan
    (company_id, sales_rep_id, customer_id, plan_date, source, created_by)
  values
    (p_company_id, p_sales_rep_id, p_customer_id, v_today, v_source, auth.uid())
  on conflict (company_id, sales_rep_id, customer_id, plan_date)
  do update set status = 'planned', source = v_source, updated_at = now()
  returning id into v_id;

  return v_id;
end;
$function$;

revoke all on function public.add_rep_visit_plan(uuid, uuid, uuid, date) from public, anon;
grant execute on function public.add_rep_visit_plan(uuid, uuid, uuid, date) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 7) admin_assign_customers — توزيع مجموعة عملاء على مجموعة مناديب
-- ---------------------------------------------------------------------------
create or replace function public.admin_assign_customers(
    p_company_id uuid,
    p_customer_ids uuid[],
    p_sales_rep_ids uuid[]
)
returns integer
language plpgsql
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_count integer := 0;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can assign customers'
      using errcode = '42501';
  end if;

  if p_customer_ids is null or array_length(p_customer_ids, 1) is null
     or p_sales_rep_ids is null or array_length(p_sales_rep_ids, 1) is null then
    return 0;
  end if;

  insert into public.customer_reps (company_id, customer_id, sales_rep_id, created_by)
  select p_company_id, c.id, sr.id, auth.uid()
    from public.customers c
    join public.sales_reps sr
      on sr.company_id = p_company_id
   where c.company_id = p_company_id
     and c.id = any (p_customer_ids)
     and sr.id = any (p_sales_rep_ids)
     and sr.is_active = true
  on conflict (customer_id, sales_rep_id) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

revoke all on function public.admin_assign_customers(uuid, uuid[], uuid[]) from public, anon;
grant execute on function public.admin_assign_customers(uuid, uuid[], uuid[]) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 8) admin_unassign_customers — فك التوزيع (p_sales_rep_ids = null يعني الكل)
-- ---------------------------------------------------------------------------
create or replace function public.admin_unassign_customers(
    p_company_id uuid,
    p_customer_ids uuid[],
    p_sales_rep_ids uuid[] default null::uuid[]
)
returns integer
language plpgsql
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_count integer := 0;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can unassign customers'
      using errcode = '42501';
  end if;

  if p_customer_ids is null or array_length(p_customer_ids, 1) is null then
    return 0;
  end if;

  delete from public.customer_reps cr
   where cr.company_id = p_company_id
     and cr.customer_id = any (p_customer_ids)
     and (p_sales_rep_ids is null or cr.sales_rep_id = any (p_sales_rep_ids));

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

revoke all on function public.admin_unassign_customers(uuid, uuid[], uuid[]) from public, anon;
grant execute on function public.admin_unassign_customers(uuid, uuid[], uuid[]) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 9) admin_set_visit_weekday — يوم الأسبوع لكل (عميل، مندوب)
--    p_weekday = null يرجّع العميل للخطة التلقائية.
-- ---------------------------------------------------------------------------
create or replace function public.admin_set_visit_weekday(
    p_company_id uuid,
    p_customer_ids uuid[],
    p_sales_rep_id uuid,
    p_weekday smallint
)
returns integer
language plpgsql
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_count integer := 0;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can set the visit day'
      using errcode = '42501';
  end if;

  if p_customer_ids is null or array_length(p_customer_ids, 1) is null then
    return 0;
  end if;

  -- الصف لازم يكون موجود الأول (يوم لعميل مش متوزّع على المندوب ده مش منطقي).
  perform public.admin_assign_customers(p_company_id, p_customer_ids, array[p_sales_rep_id]);

  update public.customer_reps cr
     set visit_weekday = p_weekday,
         updated_at = now()
   where cr.company_id = p_company_id
     and cr.customer_id = any (p_customer_ids)
     and cr.sales_rep_id = p_sales_rep_id;

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

revoke all on function public.admin_set_visit_weekday(uuid, uuid[], uuid, smallint) from public, anon;
grant execute on function public.admin_set_visit_weekday(uuid, uuid[], uuid, smallint) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 10) get_company_customer_assignments — مين مسؤول عن كل عميل
-- ---------------------------------------------------------------------------
create or replace function public.get_company_customer_assignments(p_company_id uuid)
returns table(
    customer_id uuid,
    sales_rep_id uuid,
    sales_rep_name text,
    visit_weekday smallint,
    is_active boolean
)
language plpgsql
stable
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  select cr.customer_id,
         cr.sales_rep_id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         cr.visit_weekday,
         sr.is_active
    from public.customer_reps cr
    join public.sales_reps sr
      on sr.id = cr.sales_rep_id and sr.company_id = cr.company_id
    left join auth.users u
      on u.id = sr.user_id
   where cr.company_id = p_company_id
   order by cr.customer_id, coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم');
end;
$function$;

revoke all on function public.get_company_customer_assignments(uuid) from public, anon;
grant execute on function public.get_company_customer_assignments(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 11) get_company_visit_plan — خطة يوم لكل المناديب (شاشة حسابي)
-- ---------------------------------------------------------------------------
create or replace function public.get_company_visit_plan(
    p_company_id uuid,
    p_date date default current_date,
    p_sales_rep_id uuid default null::uuid
)
returns table(
    plan_id uuid,
    plan_date date,
    sales_rep_id uuid,
    sales_rep_name text,
    customer_id uuid,
    customer_name text,
    phone text,
    balance numeric,
    last_visit_at timestamp with time zone,
    visit_weekday smallint,
    source text,
    status text
)
language plpgsql
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_date date := coalesce(p_date, current_date);
  v_rep  record;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  for v_rep in
    select sr.id
      from public.sales_reps sr
     where sr.company_id = p_company_id
       and sr.is_active = true
       and (p_sales_rep_id is null or sr.id = p_sales_rep_id)
  loop
    perform public.ensure_rep_visit_plan(p_company_id, v_rep.id, v_date);
  end loop;

  return query
  select pl.id,
         pl.plan_date,
         pl.sales_rep_id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         cr.visit_weekday,
         pl.source,
         pl.status
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    join public.sales_reps sr
      on sr.id = pl.sales_rep_id and sr.company_id = pl.company_id
    left join auth.users u
      on u.id = sr.user_id
    left join public.customer_reps cr
      on cr.customer_id = pl.customer_id and cr.sales_rep_id = pl.sales_rep_id
    left join lateral (
      select max(v.visit_date) as last_visit_at
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
    ) lv on true
   where pl.company_id = p_company_id
     and pl.plan_date = v_date
     and pl.status in ('planned', 'done')
     and (p_sales_rep_id is null or pl.sales_rep_id = p_sales_rep_id)
   order by coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'), coalesce(c.balance, 0) desc, c.name;
end;
$function$;

revoke all on function public.get_company_visit_plan(uuid, date, uuid) from public, anon;
grant execute on function public.get_company_visit_plan(uuid, date, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 12) get_company_visit_week — أرقام 7 أيام لشريط الأسبوع وللإحصاء
-- ---------------------------------------------------------------------------
create or replace function public.get_company_visit_week(
    p_company_id uuid,
    p_start date default current_date,
    p_sales_rep_id uuid default null::uuid
)
returns table(
    day date,
    planned integer,
    done integer,
    collected numeric
)
language plpgsql
stable
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_start date := coalesce(p_start, current_date);
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  select d.day::date,
         (select count(*)::int
            from public.rep_visit_plan pl
           where pl.company_id = p_company_id
             and pl.plan_date = d.day::date
             and pl.status in ('planned', 'done')
             and (p_sales_rep_id is null or pl.sales_rep_id = p_sales_rep_id)),
         (select count(*)::int
            from public.sales_rep_visits v
           where v.company_id = p_company_id
             and v.visit_date::date = d.day::date
             and (p_sales_rep_id is null or v.sales_rep_id = p_sales_rep_id)),
         (select coalesce(sum(cp.amount), 0)::numeric
            from public.customer_payments cp
           where cp.company_id = p_company_id
             and cp.created_at::date = d.day::date
             and (p_sales_rep_id is null or cp.sales_rep_id = p_sales_rep_id))
    from generate_series(v_start, v_start + 6, interval '1 day') as d(day);
end;
$function$;

revoke all on function public.get_company_visit_week(uuid, date, uuid) from public, anon;
grant execute on function public.get_company_visit_week(uuid, date, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 13) get_company_visit_followups — المتابعة لكل المناديب
-- ---------------------------------------------------------------------------
create or replace function public.get_company_visit_followups(
    p_company_id uuid,
    p_days integer default 7,
    p_sales_rep_id uuid default null::uuid
)
returns table(
    kind text,
    sales_rep_id uuid,
    sales_rep_name text,
    customer_id uuid,
    customer_name text,
    phone text,
    balance numeric,
    last_visit_at timestamp with time zone,
    last_outcome text,
    plan_id uuid,
    plan_date date
)
language plpgsql
stable
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_days integer := greatest(1, coalesce(p_days, 7));
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  select 'due'::text,
         sr.id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         null::uuid,
         null::date
    from public.sales_reps sr
    left join auth.users u on u.id = sr.user_id
    join public.customers c on c.company_id = sr.company_id
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = c.company_id
         and v.sales_rep_id = sr.id
         and v.customer_id = c.id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where sr.company_id = p_company_id
     and sr.is_active = true
     and (p_sales_rep_id is null or sr.id = p_sales_rep_id)
     and c.is_active = true
     and (
       exists (
         select 1 from public.customer_reps cr
          where cr.customer_id = c.id and cr.sales_rep_id = sr.id
       )
       or not exists (
         select 1 from public.customer_reps cr2 where cr2.customer_id = c.id
       )
     )
     and (
       coalesce(c.balance, 0) > 0
       or lv.last_visit_at is null
       or lv.last_visit_at < now() - make_interval(days => v_days)
     )
     and not exists (
       select 1 from public.sales_rep_visits vt
        where vt.company_id = c.company_id
          and vt.sales_rep_id = sr.id
          and vt.customer_id = c.id
          and vt.visit_date::date = current_date
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = sr.id
          and pl.customer_id = c.id
          and pl.plan_date = current_date
          and pl.status = 'planned'
     )
   order by coalesce(c.balance, 0) desc, lv.last_visit_at nulls first
   limit 200;

  return query
  select 'missed'::text,
         pl.sales_rep_id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         pl.id,
         pl.plan_date
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    join public.sales_reps sr
      on sr.id = pl.sales_rep_id and sr.company_id = pl.company_id
    left join auth.users u on u.id = sr.user_id
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where pl.company_id = p_company_id
     and (p_sales_rep_id is null or pl.sales_rep_id = p_sales_rep_id)
     and pl.status = 'planned'
     and pl.plan_date < current_date
     and pl.plan_date >= current_date - 14
   order by pl.plan_date desc
   limit 200;
end;
$function$;

revoke all on function public.get_company_visit_followups(uuid, integer, uuid) from public, anon;
grant execute on function public.get_company_visit_followups(uuid, integer, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 14) get_company_visits — سجل الزيارات لكل المناديب
-- ---------------------------------------------------------------------------
create or replace function public.get_company_visits(
    p_company_id uuid,
    p_from date default null::date,
    p_to date default null::date,
    p_sales_rep_id uuid default null::uuid
)
returns table(
    id uuid,
    sales_rep_id uuid,
    sales_rep_name text,
    customer_id uuid,
    customer_name text,
    visit_date timestamp with time zone,
    outcome text,
    notes text,
    invoice_number text,
    payment_amount numeric
)
language plpgsql
stable
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  select v.id,
         v.sales_rep_id,
         coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), u.email, 'بدون اسم'),
         v.customer_id,
         c.name,
         v.visit_date,
         v.outcome,
         v.notes,
         s.invoice_number,
         coalesce(
           cp.amount,
           case
             when s.id is not null and coalesce(s.status, '') <> 'cancelled' then s.total
           end
         ) as payment_amount
    from public.sales_rep_visits v
    left join public.customers c
      on c.id = v.customer_id and c.company_id = v.company_id
    left join public.sales_reps sr
      on sr.id = v.sales_rep_id and sr.company_id = v.company_id
    left join auth.users u on u.id = sr.user_id
    left join public.sales s
      on s.id = v.sale_id and s.company_id = v.company_id
    left join public.customer_payments cp
      on cp.id = v.payment_id and cp.company_id = v.company_id
   where v.company_id = p_company_id
     and (p_sales_rep_id is null or v.sales_rep_id = p_sales_rep_id)
     and (p_from is null or v.visit_date::date >= p_from)
     and (p_to is null or v.visit_date::date <= p_to)
   order by v.visit_date desc
   limit 300;
end;
$function$;

revoke all on function public.get_company_visits(uuid, date, date, uuid) from public, anon;
grant execute on function public.get_company_visits(uuid, date, date, uuid) to authenticated, service_role;

commit;
