-- 202612221300_assignment_cleanup_and_followups.sql
--
-- ١) تنظيف الصفوف القديمة عند التوزيع:
--    ensure_rep_visit_plan بتولّد صفوف 'auto' لكل عميل غير متوزّع على أي مندوب.
--    لما العميل يتوزّع، الصفوف اللي اتولّدت قبل التوزيع كانت بتفضل وتظهر
--    للمندوب القديم في خطة اليوم. دلوقتي:
--      • admin_assign_customers: بعد الإسناد، بنمسح صفوف 'auto' المستقبلية
--        (plan_date >= current_date وstatus='planned') للعميل ده لأي مندوب
--        مش ضمن التوزيع الجديد.
--      • admin_unassign_customers: لما مندوب يتشال، صفوفه الـ'auto' المستقبلية
--        للعميل ده بتتمسح برضه.
--    الصفوف اللي اتأكدت (done) أو اللي مصدرها 'rep' (حد أضافها بنفسه) مش بتتمسح.
--
-- ٢) المتابعة: get_company_visit_followups كانت بتستبعد العميل من «مستحق
--    زيارة» بمجرد وجود صف خطة 'planned' لليوم. ولما الخطة اليومية تتولّد
--    لكل المناديب، التاب كان بيفضى بالكامل. الاستبعاد بقى للصفوف اللي
--    status='done' بس (زيارة اتعملت فعلًا).

begin;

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

  -- الصفوف اللي اتولّدت تلقائيًا قبل التوزيع لمندوب مش ضمن التوزيع الجديد.
  delete from public.rep_visit_plan pl
   where pl.company_id = p_company_id
     and pl.customer_id = any (p_customer_ids)
     and pl.plan_date >= current_date
     and pl.status = 'planned'
     and pl.source = 'auto'
     and not (pl.sales_rep_id = any (p_sales_rep_ids));

  return v_count;
end;
$function$;

create or replace function public.admin_unassign_customers(
  p_company_id uuid,
  p_customer_ids uuid[],
  p_sales_rep_ids uuid[] default null
)
returns integer
language plpgsql
security definer
set search_path to 'public', 'auth', 'pg_temp'
as $function$
declare
  v_count   integer := 0;
  v_removed uuid[];
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can unassign customers'
      using errcode = '42501';
  end if;

  if p_customer_ids is null or array_length(p_customer_ids, 1) is null then
    return 0;
  end if;

  with gone as (
    delete from public.customer_reps cr
     where cr.company_id = p_company_id
       and cr.customer_id = any (p_customer_ids)
       and (p_sales_rep_ids is null or cr.sales_rep_id = any (p_sales_rep_ids))
    returning cr.sales_rep_id
  )
  select count(*)::integer,
         coalesce(array_agg(distinct sales_rep_id), '{}'::uuid[])
    into v_count, v_removed
    from gone;

  -- خطة اليوم للمندوب اللي اتشال: الصفوف التلقائية المستقبلية بتتمسح.
  if array_length(v_removed, 1) is not null then
    delete from public.rep_visit_plan pl
     where pl.company_id = p_company_id
       and pl.customer_id = any (p_customer_ids)
       and pl.sales_rep_id = any (v_removed)
       and pl.plan_date >= current_date
       and pl.status = 'planned'
       and pl.source = 'auto';
  end if;

  return v_count;
end;
$function$;

-- ٣) جسم الدالة بعد التعديل (نفس الحي بالحرف ما عدا شرط الحالة أعلاه)
CREATE OR REPLACE FUNCTION public.get_company_visit_followups(p_company_id uuid, p_days integer DEFAULT 7, p_sales_rep_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(kind text, sales_rep_id uuid, sales_rep_name text, customer_id uuid, customer_name text, phone text, balance numeric, last_visit_at timestamp with time zone, last_outcome text, plan_id uuid, plan_date date)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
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
          and pl.status = 'done'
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

commit;
