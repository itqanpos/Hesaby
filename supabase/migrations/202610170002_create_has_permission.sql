-- ============================================================================
-- Migration : 202610170002_create_has_permission.sql
-- الغرض     : تعريف `public.has_permission(uuid, text)` في الـmigrations.
--
-- المشكلة   : الدالة دي معرّفة في `supabase/baseline/hesaby_production_baseline.sql`
--             بس (حوالي سطر 8305)، ومش في أي migration — و17 ملف migration
--             بيستخدموها من غير ما يعرّفوها. أي bootstrap من
--             `supabase/migrations/` لوحده بيفشل عند أول ملف بيعمل policy
--             بتناديها (أول واحد: 202610260001_sale_payments.sql).
--
-- ليه في المكان ده بالظبط:
--   * الجسم مكتوب بـLANGUAGE sql، وPostgreSQL بيفسر جسم الدالة وقت الإنشاء
--     (مش وقت التنفيذ). فالجداول والأعمدة اللي بقتقراها لازم تكون موجودة:
--       - `public.company_members`         → 202609300003
--       - `company_members.denied_permissions` → 202610170001
--   * أول ملف بيستخدمها في policy هو 202610260001، فالملف ده قبليه.
--   * لو تحويل الـallow-list (202612170081) نزل يوم من الأيام، فهو بعد الملف
--     ده في الترتيب، فبيقدر يقلب الجسم براحته.
--
-- المصدر    : الجسم منقول حرفيًا من تعريف الدالة الحية على الإنتاج
--             (dump 2026-12-16 15:56). **قبل الدمج لازم يتأكد من
--             `pg_get_functiondef` على الإنتاج** — الاستعلام في آخر الملف.
--
-- اللي مش بيمسه: مفيش أي جدول أو عمود أو policy. `create or replace`،
-- فتشغيله على الإنتاج لا يغيّر شيئًا لو الجسم مطابق.
--
-- التراجع    : مفيش حاجة تترجع. لو اتحذف الملف، أول migration بيستخدم
--             has_permission هيفشل من جديد — وده بالظبط العيب اللي بيصلحه.
-- ============================================================================

begin;

create or replace function public.has_permission(p_company_id uuid, p_permission text)
returns boolean
language sql
stable
security definer
set search_path to 'public', 'auth'
as $function$
  select coalesce(
    (
      select
        case
          when m.role = 'owner' then true
          else not (p_permission = any(m.denied_permissions))
        end
      from public.company_members m
      where m.company_id = p_company_id
        and m.user_id    = auth.uid()
        and m.is_active  = true
      limit 1
    ),
    false
  );
$function$;

comment on function public.has_permission(uuid, text) is
  'الصلاحية الفعلية للعضو الحالي في شركة: owner دائمًا true، وغيره true إلا لو الكود مكتوب في denied_permissions. SECURITY DEFINER.';

-- anon مالوش دعوة: الدالة بتقرا auth.uid() وبترجع false له، والأفضل مايكونش
-- عنده execute أصلًا. الـevent trigger في 202612140075 بيسحبها منه بعد كده،
-- بس بنسحبها هنا صراحة عشان الملف يقف على رجليه.
revoke all on function public.has_permission(uuid, text) from public, anon;
grant execute on function public.has_permission(uuid, text) to authenticated, service_role;

-- تحقق: الدالة موجودة، SECURITY DEFINER، والتوقيع صح.
do $$
declare
  v_oid     oid := to_regprocedure('public.has_permission(uuid, text)');
  v_secdef  boolean;
  v_lang    text;
begin
  if v_oid is null then
    raise exception 'has_permission(uuid, text) لسه مش موجودة بعد الإنشاء';
  end if;

  select p.prosecdef, l.lanname
    into v_secdef, v_lang
    from pg_proc p
    join pg_language l on l.oid = p.prolang
   where p.oid = v_oid;

  if not v_secdef then
    raise exception 'has_permission لازم تكون security definer';
  end if;

  if v_lang <> 'sql' then
    raise exception 'has_permission لازم تكون language sql، طلعت %', v_lang;
  end if;

  if has_function_privilege('anon', v_oid, 'EXECUTE') then
    raise exception 'anon لسه عنده execute على has_permission';
  end if;

  raise notice 'has_permission: ok (sql, security definer, anon محروم)';
end $$;

commit;

-- ---------------------------------------------------------------------------
-- البوابة قبل الدمج: الجسم لازم يطابق الإنتاج حرفيًا.
-- يشغّلها الـDevOps على الإنتاج:
--
--   select pg_get_functiondef('public.has_permission(uuid, text)'::regprocedure);
--
-- ويقارن مع الجسم فوق. لو فيه أي اختلاف، **الجسم اللي من الإنتاج هو اللي
-- يتنقل**، مش العكس.
--
-- تحقق بعد التنفيذ على الإنتاج (اختياري، مفيش تغيير متوقع):
--   select p.proname, p.prosecdef, l.lanname, p.proconfig
--     from pg_proc p join pg_language l on l.oid = p.prolang
--    where p.oid = 'public.has_permission(uuid, text)'::regprocedure;
--   -- المتوقع: prosecdef = true، lanname = sql،
--   -- proconfig = {search_path=public, auth}
