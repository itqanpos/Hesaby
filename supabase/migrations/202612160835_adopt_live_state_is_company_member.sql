-- ============================================================================
-- Migration : 202612160835_adopt_live_state_is_company_member.sql
-- Purpose   : **adopt live state** — تسجيل `is_company_member` كما هي على اللايف.
--
--             التعريف تحت منقول من `pg_get_functiondef` **حرفيًا**.
--
--             الانحراف عن الريبو: `search_path` على اللايف
--             `'public', 'extensions'`، وفي الريبو (`202609300003`) `public, auth`.
--             الجسم متطابق والفرق مش بيأثر سلوكيًا، وبنسجّل اللايف زي ما هو
--             بالقصد — الغرض إن الريبو يطابق البرودكشن. أي توحيد للـsearch_path
--             يبقى ميجريشن تانية منفصلة.
--
--             ليه منفصلة عن مجموعة التقارير: الدالة دي أساس كل فحص صلاحية في
--             القاعدة، فأي رجوع لمجموعة تانية مايصحّش يسحبها معاه.
--
-- Source    : pg_get_functiondef من اللايف (Supabase project
--             emvqitmpdkkuyjzegyxf)، مسحوب 2026-12-16 08:30 القاهرة.
--             الملف الأصلي: is_company_member_live_2026-12-16T0830.sql (361 بايت).
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.is_company_member(p_company_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  );
$function$
;
-- ---------------------------------------------------------------------------
-- تحقّق: الدالة موجودة، SECURITY DEFINER، و`search_path` فيه extensions
-- (الحالة اللي على اللايف)، والجسم فيه شرط التفعيل.
-- ---------------------------------------------------------------------------
do $guard$
declare
  v_oid oid := to_regprocedure('public.is_company_member(uuid)');
begin
  if v_oid is null then
    raise exception 'adopt_live_state: is_company_member(uuid) مش موجودة';
  end if;

  if not (select p.prosecdef from pg_proc p where p.oid = v_oid) then
    raise exception 'adopt_live_state: is_company_member مش security definer';
  end if;

  if not exists (
    select 1 from pg_proc p, unnest(p.proconfig) c
     where p.oid = v_oid
       and c like 'search_path=%'
       and c like '%extensions%'
  ) then
    raise exception 'adopt_live_state: search_path مش فيه extensions زي اللايف';
  end if;

  if position('is_active = true' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    raise exception 'adopt_live_state: جسم is_company_member مش مطابق';
  end if;
end
$guard$;

commit;
