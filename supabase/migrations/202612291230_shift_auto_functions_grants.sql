-- ============================================================================
-- 202612291230_shift_auto_functions_grants.sql
--
-- سدّ فجوة صلاحيات في ميجريشن 202612291200_shift_auto_open_close:
-- الميجريشن ده عمل `revoke all ... from public` على ثلاث دوال داخلية، لكن
-- Supabase بيدي grant افتراضي لدور `authenticated` على أي دالة جديدة في
-- schema public، فالـrevoke من public لوحده ما شالهمش. النتيجة كانت إن أي
-- مستخدم مسجّل (كاشير في أي شركة) يقدر ينفّذهم مباشرة عبر PostgREST.
--
-- الدوال التلاتة دي **داخلية** ومش بينادي عليها أي كود من جهة العميل
-- (اتأكد بالبحث في الفرع feat/shift-auto-policy: الكلاينت بينادي
-- close_stale_shifts و open_shift_auto و record_late_shift_count بس):
--   * close_shift_auto(uuid)        — بتتقفل من close_stale_shifts ومن الترجر،
--                                     والاتنين security definer مالكهم postgres.
--   * shift_expected_cash(uuid)     — بتتحسب جوه close_shift_auto و
--                                     record_late_shift_count.
--   * close_stale_shifts_all()      — بتتنفّذ من جوب pg_cron (مالكه postgres).
--
-- عشان كده بنشيل EXECUTE من authenticated (ومن anon زيادة للأمان) ونسيبها
-- لـ postgres و service_role بس. الدوال التلاتة التانية (close_stale_shifts،
-- open_shift_auto، record_late_shift_count) بتفضل متاحة لـ authenticated زي
-- ما هي، وجواها فحص عضوية/دور.
--
-- idempotent: revoke متكرر مالوش أثر، والملف begin/commit.
-- ============================================================================

begin;

revoke execute on function public.close_shift_auto(uuid)      from authenticated;
revoke execute on function public.shift_expected_cash(uuid)  from authenticated;
revoke execute on function public.close_stale_shifts_all()   from authenticated;

revoke execute on function public.close_shift_auto(uuid)      from anon;
revoke execute on function public.shift_expected_cash(uuid)  from anon;
revoke execute on function public.close_stale_shifts_all()   from anon;

comment on function public.close_shift_auto(uuid) is
  'داخلية: قفل إجباري لوردية مفتوحة بالمتوقع، من غير معدود. مش متاحة للعميل — بتتنفّذ من close_stale_shifts ومن ترجر حركة الكاش (security definer).';

comment on function public.shift_expected_cash(uuid) is
  'داخلية: المتوقع في الدرج لوردية (الافتتاحي + حركات حسابات الكاش). مش متاحة للعميل.';

comment on function public.close_stale_shifts_all() is
  'داخلية: بتلف على كل الشركات المفعّل عندها shift_auto_close وتقفل ورديات الأيام اللي فاتت. بتتنفّذ من جوب pg_cron. مش متاحة للعميل.';

commit;
