-- 202612210024_notify_send_push.sql
-- ٣ منطقها مختلف — notify_send_push()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.notify_send_push()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'net'
AS $function$
declare
  v_key  text;
  v_req  bigint;
  v_demo boolean := coalesce(current_setting('hesaby.demo_seed', true), '') = 'on';
begin
  -- (أ) بيانات الديمو: الإشعار نفسه بيتسجل عادي (عشان الشاشة تشتغل)،
  --     لكن مفيش إرسال. ده اللي كان بيعمل 34 نداء في ثانية.
  if v_demo then
    insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
    values (new.id, new.company_id, new.user_id, 'skipped', 'demo_seed');
    return new;
  end if;

  -- (ب) السر من الـvault. أي فشل هنا ما يوقفش الـinsert.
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

  if v_key is null or btrim(v_key) = '' or v_key like 'PUT_%' then
    insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
    values (new.id, new.company_id, new.user_id, 'skipped', 'no_secret');
    return new;
  end if;

  -- (ج) الإرسال نفسه. 30 ثانية بدل 5.
  begin
    v_req := net.http_post(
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
      timeout_milliseconds := 30000
    );

    insert into public.push_dispatch_log (notification_id, company_id, user_id, request_id, state)
    values (new.id, new.company_id, new.user_id, v_req, 'queued');
  exception
    when others then
      insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
      values (new.id, new.company_id, new.user_id, 'error', left(sqlerrm, 300));
  end;

  return new;
end;
$function$;

-- md5(prosrc) على الحي: dae18c6c7db23419623b8f03d6d9978b
