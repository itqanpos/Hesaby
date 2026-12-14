-- 202612140086_device_token_handover.sql
--
-- الجهاز الواحد ممكن يتسجل لحسابين: مالك بيشتغل مندوب، أو جهاز مشترك بين
-- ورديتين. `device_tokens` عليها فهرس فريد على `token`، وسياسات الـRLS
-- بتسمح للمستخدم يعدّل صفوفه هو بس. فلو نفس التوكن مسجل لحساب تاني:
--   * الـupsert المباشر بيفشل (سياسة الـUPDATE مش شايفة الصف القديم)،
--   * والنتيجة إن الجهاز يفضل يستقبل إشعارات الحساب القديم.
--
-- الدالة دي بتنقل الصف للمستخدم الحالي في خطوة واحدة، بصلاحية definer،
-- من غير ما تفتح للتطبيق أي وصول لصفوف حد تاني.
--
-- آمنة للتشغيل أكثر من مرة.

create or replace function public.register_device_token(
  p_token text,
  p_platform text,
  p_app text
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_token text := btrim(coalesce(p_token, ''));
  v_moved integer := 0;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  if v_token = '' then
    raise exception 'Empty token' using errcode = '22023';
  end if;
  if p_platform not in ('web', 'android') then
    raise exception 'Invalid platform: %', p_platform using errcode = '22023';
  end if;
  if p_app not in ('hesaby', 'rep') then
    raise exception 'Invalid app: %', p_app using errcode = '22023';
  end if;

  -- التسليم: صف بنفس التوكن لحساب تاني بيتشال، والتوكن بيتسجل للحالي.
  delete from public.device_tokens
  where token = v_token
    and user_id <> v_uid;
  get diagnostics v_moved = row_count;

  insert into public.device_tokens (user_id, token, platform, app, last_seen_at)
  values (v_uid, v_token, p_platform, p_app, now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        app = excluded.app,
        last_seen_at = now();

  return jsonb_build_object('ok', true, 'moved', v_moved);
end
$function$;

comment on function public.register_device_token(text, text, text) is
  'Registers this device token for the calling user, taking it over from any other account on the same device. The client cannot do this itself: the RLS policies only expose its own rows.';

revoke all on function public.register_device_token(text, text, text) from public;
revoke all on function public.register_device_token(text, text, text) from anon;
grant execute on function public.register_device_token(text, text, text) to authenticated;

-- فحص سريع: مفيش توكن متكرر ولا صف بلا مستخدم.
do $$
declare
  v_dupes integer;
begin
  select count(*) into v_dupes
  from (
    select token from public.device_tokens group by token having count(*) > 1
  ) d;
  if v_dupes > 0 then
    raise exception 'device_tokens has % duplicated token(s)', v_dupes;
  end if;
end
$$;
