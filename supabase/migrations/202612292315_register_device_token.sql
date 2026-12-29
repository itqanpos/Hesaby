-- ============================================================================
-- 202612292315_register_device_token.sql
--
-- تسجيل توكن الإشعارات (FCM) من غير ما يتعلق بملكية الصف القديمة.
--
-- المشكلة: `device_tokens.token` فريد على مستوى القاعدة، وتوكن فايربيز واحد
-- لكل جهاز + تطبيق. لو الجهاز ده دخل عليه حساب تاني قبل كده (جهاز مشترك،
-- أو اختبار بحساب شركة تانية)، الصف بقى ملك الحساب القديم. لما الحساب الجديد
-- يعمل `upsert` على نفس التوكن، Postgres بيدخل مسار `do update` وسياسة
-- RLS بتاعة UPDATE بتقارن `user_id = auth.uid()` بالصف **القديم**، فبترفض:
--
--   new row violates row-level security policy (USING expression)
--
-- النتيجة اللي محمد شافها: «الإذن ممنوح، بس التوكن ما اتسجلش على السيرفر»،
-- و«جرّب تاني» ما بينفعش أبدًا، والإشعارات مش بتوصل للموبايل.
--
-- الحل: دالة security definer بتسجّل التوكن للحساب اللي داخل دلوقتي، وبتنقل
-- ملكية التوكن له لو كان مسجّل لحساب تاني — وده الصح: التوكن بيوصف الجهاز،
-- وصاحبه هو اللي مسجّل دخول عليه الآن.
--
-- الأمان: الدالة بتاخد user_id من auth.uid() بس (مفيش بارامتر للمستخدم)،
-- وsearch_path مثبّت، والتنفيذ لـ authenticated لوحده.
--
-- ملاحظة: القاعدة الحية فيها نسخة من الدالة بترجّع jsonb من غير grant
-- لـ authenticated، فالميجريشن بيعيد تعريفها بنفس التوقيع وبيصحّح الـgrants.
--
-- idempotent: drop if exists + create + grants متكررة مالهمش أثر.
-- ============================================================================

begin;

-- التوقيع واحد لكن نوع الإرجاع اتغيّر في نسخة سابقة على القاعدة الحية،
-- و`create or replace` ما بيغيّرش نوع الإرجاع — فبنشيلها الأول.
drop function if exists public.register_device_token(text, text, text);

create function public.register_device_token(
  p_token text,
  p_platform text,
  p_app text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_token text := btrim(coalesce(p_token, ''));
  v_platform text := coalesce(nullif(btrim(p_platform), ''), 'android');
  v_app text := coalesce(nullif(btrim(p_app), ''), 'hesaby');
  v_moved integer := 0;
begin
  -- من غير مستخدم مسجّل مفيش صف يتكتب، وده مش خطأ على السيرفر.
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  end if;

  if v_token = '' then
    return jsonb_build_object('ok', false, 'reason', 'empty_token');
  end if;

  if v_platform not in ('web', 'android') then
    raise exception 'unsupported platform: %', v_platform using errcode = '22023';
  end if;

  if v_app not in ('hesaby', 'rep') then
    raise exception 'unsupported app: %', v_app using errcode = '22023';
  end if;

  -- التوكن بيوصف الجهاز: لو مسجّل لحساب تاني، بيتنقل للحساب اللي داخل الآن.
  delete from public.device_tokens
   where token = v_token
     and user_id <> v_uid;
  get diagnostics v_moved = row_count;

  insert into public.device_tokens (user_id, token, platform, app, last_seen_at)
  values (v_uid, v_token, v_platform, v_app, now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        app = excluded.app,
        last_seen_at = now();

  return jsonb_build_object('ok', true, 'moved', v_moved);
end;
$$;

revoke all on function public.register_device_token(text, text, text) from public;
revoke all on function public.register_device_token(text, text, text) from anon;
grant execute on function public.register_device_token(text, text, text)
  to authenticated;

comment on function public.register_device_token(text, text, text) is
  'يسجّل توكن FCM للجهاز للحساب المسجّل دخوله الآن، وينقل ملكيته لو كان مسجّل لحساب تاني.';

commit;
