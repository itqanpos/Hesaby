-- ============================================================================
-- Migration : 202612222000_device_usage_stale_aging.sql
-- Purpose   : الجهاز اللي مش دخل من 30 يوم ما يحتلش مكان في الباقة.
--
-- المشكلة: العد كان `count(*) from company_devices where removed_at is null`،
-- فصف واحد قديم بيقفل مقعد للأبد. على الويب كل بروفايل متصفح نضيف (incognito،
-- مسح بيانات الموقع، أداة تيست بكونتيكست جديد) بيولّد `device_key` جديد =
-- صف جديد، فعميل على باقة 3 أجهزة بيتقفل وهو عنده جهاز واحد حقيقي.
-- شوفناها فعليًا: شركة في التيست وصلت 13 صف على حد 3.
--
-- الحل: العد يستثني الصفوف اللي `last_seen_at` أقدم من 30 يوم. الصف مش
-- بيتشال من الجدول ومفيش أي داتا بتتغير — بيتشال من **العد** بس. يعني:
--   • جهاز مستخدم فعليًا بيتحدّث `last_seen_at` بتاعه كل جلسة، فمش بيتقادم.
--   • جهاز قديم بيتقادم، ولو رجع صاحبه يفتح من نفس المتصفح، `register_device`
--     بيلاقي الصف موجود و`removed_at is null` ويرجّعه مسموح **قبل** فحص الحد،
--     فمفيش حد بيتقفل وهو راجع لجهازه.
--
-- التغيير في مكان واحد: `company_usage` — وده اللي بيقرا منه كل حاجة:
-- التريجر `trg_plan_limit_devices`، والدالة `register_device`،
-- و`company_limits_snapshot` (كارت «13 / 3» جوه التطبيق)، و`plan_limit_message`
-- بياخد العدد كـ parameter فبيتغيّر معاه تلقائيًا.
--
-- آمنة تتشغل أكتر من مرة (`create or replace`). مفيش داتا بتتغير ومفيش backfill.
-- جسم الدالة القديم مأخوذ من `live_functions_snapshot_2026-12-20.sql` (مش من
-- الميجريشنز) — قبل التطبيق قارن بـ `pg_get_functiondef` عشان لو حصل تغيير
-- أحدث مش يترجع بالغلط.
-- ============================================================================

create or replace function public.company_usage(p_company_id uuid, p_kind text)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select case p_kind
           when 'users' then
             (select count(*)::int from public.company_members
               where company_id = p_company_id and is_active)
           when 'branches' then
             (select count(*)::int from public.branches
               where company_id = p_company_id and is_active)
           when 'reps' then
             (select count(*)::int from public.sales_reps
               where company_id = p_company_id and is_active)
           when 'products' then
             (select count(*)::int from public.products
               where company_id = p_company_id and is_active)
           when 'devices' then
             (select count(*)::int from public.company_devices
               where company_id = p_company_id
                 and removed_at is null
                 and last_seen_at > now() - interval '30 days')
         end;
$$;
comment on function public.company_usage(uuid, text) is
  'الاستخدام الحالي لبند واحد: الصفوف النشطة بس. والأجهزة: غير المحذوفة واللي دخلت خلال 30 يوم.';

revoke all on function public.company_usage(uuid, text) from public, anon;
grant execute on function public.company_usage(uuid, text) to authenticated;

do $verify$
declare
  v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname = 'company_usage'
     and pg_get_function_identity_arguments(p.oid) = 'p_company_id uuid, p_kind text'
   limit 1;

  if v_def is null then
    raise exception 'company_usage مش موجودة';
  end if;
  if position('last_seen_at' in v_def) = 0 then
    raise exception 'التقادم مش متطبق على عد الأجهزة';
  end if;
  if position('30 days' in v_def) = 0 then
    raise exception 'مدة التقادم مش 30 يوم';
  end if;
  -- البنود التانية لازم تفضل زي ما هي
  if position('is_active' in v_def) = 0 then
    raise exception 'فلاتر البنود التانية ضاعت';
  end if;
end
$verify$;
