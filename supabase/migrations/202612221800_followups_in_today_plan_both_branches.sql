-- ============================================================================
-- Migration : 202612221800_followups_in_today_plan_both_branches.sql
-- Purpose   : `in_today_plan` في **الفرعين** (due و missed)، مع إصلاح تعارض
--             بين ميجريشنتين اتنين على نفس الدالة.
--
-- المشكلة 1 (محمد، 2026-12-22): عميل عنده صف خطة النهاردة **و** خطة سابقة ما
-- تمتش بيظهر في «مخطط ما تمش» بزرار «أضف للخطة» بدل شارة «في خطة اليوم».
-- السبب: العمود كان `false` ثابت في فرع missed.
--
-- المشكلة 2 (تعارض حقيقي): 202612221130 ضافت العمود، و202612221400 كتبت
-- الدالة من جديد **من غير العمود** بنوع إرجاع قديم. `create or replace` ما
-- بيغيّرش نوع الإرجاع، فـ202612221400 بتفشل لو 1130 اتطبّقت قبلها — ولو
-- العكس، العمود بيختفي والتطبيق بياخد `null`.
-- الحل هنا: `drop` + `create` بتعريف واحد فيه **الاتنين**: العمود في الفرعين
-- + نافذة p_days في فرع missed.
--
-- مفيش داتا بتتلمس.
-- ============================================================================

begin;

drop function if exists public.get_company_visit_followups(uuid, integer, uuid);

CREATE OR REPLACE FUNCTION public.get_company_visit_followups(p_company_id uuid, p_days integer DEFAULT 7, p_sales_rep_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(kind text, sales_rep_id uuid, sales_rep_name text, customer_id uuid, customer_name text, phone text, balance numeric, last_visit_at timestamp with time zone, last_outcome text, plan_id uuid, plan_date date, in_today_plan boolean)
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
         null::date,
         exists (
           select 1 from public.rep_visit_plan pl
            where pl.company_id = p_company_id
              and pl.sales_rep_id = sr.id
              and pl.customer_id = c.id
              and pl.plan_date = current_date
              and pl.status = 'planned'
         )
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
         pl.plan_date,
         exists (
           select 1 from public.rep_visit_plan pl2
            where pl2.company_id = p_company_id
              and pl2.sales_rep_id = pl.sales_rep_id
              and pl2.customer_id = pl.customer_id
              and pl2.plan_date = current_date
              and pl2.status = 'planned'
         )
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
     -- نافذة الأيام اللي الشاشة بتبعتp_days، مش أرشيف: «فاتت» معناها فاتت في
     -- الفترة اللي بتبص عليها، مش كل خطة قديمة اتولدت في أي وقت.
     and pl.plan_date >= current_date - v_days
   order by pl.plan_date desc
   limit 200;
end;
$function$;
revoke all on function public.get_company_visit_followups(uuid, integer, uuid) from public, anon;
grant execute on function public.get_company_visit_followups(uuid, integer, uuid) to authenticated, service_role;

commit;

-- ----------------------------------------------------------------------------
-- التحقق بعد التطبيق:
--   select kind, customer_name, plan_date, in_today_plan
--   from public.get_company_visit_followups('<company_id>'::uuid, 7, null)
--   order by in_today_plan desc limit 20;
--   -- المتوقع: صفوف missed للعملاء المضافين لخطة النهاردة عليهم in_today_plan = true
--   --          وكذلك صفوف due لنفس الحالة.
-- ----------------------------------------------------------------------------
