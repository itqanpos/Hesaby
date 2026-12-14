-- 202612140095_notify_send_push_vault_secret.sql

begin;
--
-- الهدف: مفتاح إرسال الإشعارات يطلع من جسم الدالة، ويتقرا من Supabase Vault.
--
-- قبل كده: `notify_send_push()` كان فيها `v_key text := '<المفتاح>'` — مفتاح
-- نصي صريح جوّه جسم دالة في public. أي حد يقدر يقرا تعريف الدوال (أو نسخة
-- احتياطية، أو dump) بياخد المفتاح معاه.
--
-- بعد كده: الدالة بتقرا `vault.decrypted_secrets` باسم `push_dispatch_secret`.
-- **السر بيتولد هنا** لو مش موجود (32 بايت عشوائي hex) — مفيش خطوة يدوية
-- على حد، ومفيش متغير بيئة في الدالة.
--
-- التحقق من الهيدر بقى RPC: `public.push_verify_token(text)`. المقارنة في
-- القاعدة (اللي شايفة الـvault) مش في كود الدالة، والدالة ما بتقراش أي
-- سر بنفسها.
--
-- الحمايات:
--   * السر مش موجود / فاضي / لسه `PUT_...` → الدالة بترجع `new` وخلاص،
--     بنفس حماية الـPUT_ القديمة: الإشعارات ما تعطّلش الفواتير.
--   * قراءة الـvault محاطة بـexception handler: لو الـvault extension مش
--     مثبّت أو الصلاحية مقفولة، الدالة ما ترميش — التريجر بيمر عادي.
--   * نفس التوقيع ونفس التريجر: `trg_notify_send_push` على
--     `public.notifications` بيفضل زي ما هو.

-- ----------------------------------------------------------------------------
-- السر: يتولد مرة واحدة لو مش موجود. gen_random_bytes من pgcrypto (موجودة
-- في extensions على Supabase). لو مش متاحة، المايغريشن بتوقف بخطأ واضح
-- بدل ما تركّب سر ضعيف بهدوء.
-- ----------------------------------------------------------------------------
do $do$
declare
  v_secret text;
begin
  if exists (select 1 from vault.secrets where name = 'push_dispatch_secret') then
    return;
  end if;

  -- pgcrypto متثبتة على الإنتاج. لو مش موجودة بنوقف بدل ما نركّب سر ضعيف
  -- بهدوء: سر ضعيف على مسار إشعارات أسوأ من فشل واضح.
  begin
    v_secret := encode(extensions.gen_random_bytes(32), 'hex');
  exception
    when others then
      begin
        v_secret := encode(gen_random_bytes(32), 'hex');
      exception
        when others then
          raise exception 'pgcrypto gen_random_bytes is required to generate push_dispatch_secret';
      end;
  end;

  perform vault.create_secret(
    v_secret,
    'push_dispatch_secret',
    'Bearer token for the send-push edge function'
  );
end;
$do$;

-- ----------------------------------------------------------------------------
-- push_verify_token: مقارنة الهيدر بالسر اللي في الـvault.
-- ممنوحة لـservice_role بس: الـedge function هي اللي بتناديها.
-- ----------------------------------------------------------------------------
create or replace function public.push_verify_token(p_token text)
returns boolean
language plpgsql
security definer
set search_path = public, vault
as $function$
declare
  v_secret text;
begin
  if p_token is null or btrim(p_token) = '' then
    return false;
  end if;

  select decrypted_secret
    into v_secret
    from vault.decrypted_secrets
   where name = 'push_dispatch_secret'
   order by created_at desc
   limit 1;

  if v_secret is null or btrim(v_secret) = '' then
    return false;
  end if;

  return btrim(p_token) = btrim(v_secret);
end;
$function$;

comment on function public.push_verify_token(text) is
  'True when the token matches vault push_dispatch_secret. The edge function '
  'calls this instead of holding the secret itself.';

revoke all on function public.push_verify_token(text) from public;
revoke all on function public.push_verify_token(text) from anon;
revoke all on function public.push_verify_token(text) from authenticated;
grant execute on function public.push_verify_token(text) to service_role;

create or replace function public.notify_send_push()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'extensions', 'net'
as $function$
declare
  v_key text;
begin
  -- السر من الـvault. أي فشل هنا (extension مش مثبّت، صلاحية مقفولة) ما
  -- يوقفش الـinsert: بنكمل بـv_key فاضي والدالة بترجع new.
  begin
    select decrypted_secret
      into v_key
      from vault.decrypted_secrets
     where name = 'push_dispatch_secret'
     order by created_at desc
     limit 1;
  exception
    when others then
      v_key := null;
  end;

  -- حماية مزدوجة: مفيش سر، أو لسه القيمة المؤقتة، أو قيمة مش مضبوطة.
  if v_key is null
     or btrim(v_key) = ''
     or v_key like 'PUT_%' then
    return new;
  end if;

  perform net.http_post(
    url := 'https://emvqitmpdkkuyjzegyxf.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_key
    ),
    body := jsonb_build_object(
      'type', 'INSERT',
      'table', 'notifications',
      'schema', 'public',
      'record', to_jsonb(new),
      'old_record', null
    ),
    timeout_milliseconds := 5000
  );

  return new;
end;
$function$;

-- دالة تريجر: اللي بيناديها هو التريجر باسم صاحب الجدول، مش anon/authenticated.
-- بنقفل الـEXECUTE صراحةً عشان ما يبقاش فيه مسار يناديها من الـAPI.
revoke all on function public.notify_send_push() from public;
revoke all on function public.notify_send_push() from anon;
revoke all on function public.notify_send_push() from authenticated;

comment on function public.notify_send_push() is
  'Trigger on notifications: posts the row to the send-push edge function. '
  'The bearer secret is read from vault.decrypted_secrets '
  '(name = push_dispatch_secret); when it is missing the trigger returns NEW '
  'without sending, so notifications can never block a sale.';

-- التحقق بعد التنفيذ (يدوي، ما بيطبعش السر):
--   select exists (select 1 from vault.decrypted_secrets
--                   where name = 'push_dispatch_secret') as secret_present;
--   select tgname, tgenabled from pg_trigger
--    where tgrelid = 'public.notifications'::regclass and not tgisinternal;

notify pgrst, 'reload schema';

commit;
