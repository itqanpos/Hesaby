-- 032: توصيل إشعارات المنصة على تليجرام — طبقة منفصلة عن اللوحة
--
-- المبدأ: admin_notifications هو مصدر الحقيقة. اللوحة بتقرا منه، والتوصيل بيقرا
-- منه كمان. لو تليجرام وقع أو السر مش موجود، الإشعار بيفضل في اللوحة ومفيش حاجة
-- بتضيع، وكل محاولة إرسال بتتسجل في admin_notification_deliveries.
--
-- التوكن بيتخزن في Supabase Vault (vault.secrets) — مش في جدول عادي، مش في الكود،
-- مش في env. محمد هو اللي بيدخّله بنفسه، والملف ده ما بيحتويش أي سر.
--
-- آمن للتشغيل أكثر من مرة. لا يحذف بيانات.

begin;

create table if not exists public.admin_notification_deliveries (
  id              uuid primary key default gen_random_uuid(),
  notification_id uuid references public.admin_notifications(id) on delete cascade,
  channel         text not null,
  status          text not null,
  error           text,
  created_at      timestamptz not null default now()
);

create index if not exists admin_notification_deliveries_notif_idx
  on public.admin_notification_deliveries (notification_id, created_at desc);

alter table public.admin_notification_deliveries enable row level security;

drop policy if exists admin_notification_deliveries_select on public.admin_notification_deliveries;
create policy admin_notification_deliveries_select on public.admin_notification_deliveries
  for select to authenticated
  using (public.is_admin());

revoke all on public.admin_notification_deliveries from anon;
grant select on public.admin_notification_deliveries to authenticated;

create or replace function public.admin_notification_telegram()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'vault'
as $fn$
declare
  v_token text;
  v_chat  text;
  v_text  text;
begin
  select btrim(decrypted_secret, E' \t\r\n') into v_token
    from vault.decrypted_secrets where name = 'telegram_bot_token';
  select btrim(decrypted_secret, E' \t\r\n') into v_chat
    from vault.decrypted_secrets where name = 'telegram_chat_id';

  if coalesce(v_token, '') = '' or coalesce(v_chat, '') = '' then
    insert into public.admin_notification_deliveries (notification_id, channel, status, error)
    values (new.id, 'telegram', 'skipped', 'telegram_not_configured');
    return new;
  end if;

  v_text := new.title || E'\n' || new.message || E'\n'
         || to_char(new.created_at at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI');

  begin
    perform net.http_post(
      url  := 'https://api.telegram.org/bot' || v_token || '/sendMessage',
      body := jsonb_build_object(
                'chat_id', v_chat,
                'text', v_text,
                'disable_web_page_preview', true
              ),
      headers := jsonb_build_object('Content-Type', 'application/json'),
      timeout_milliseconds := 5000
    );

    insert into public.admin_notification_deliveries (notification_id, channel, status)
    values (new.id, 'telegram', 'queued');
  exception when others then
    insert into public.admin_notification_deliveries (notification_id, channel, status, error)
    values (new.id, 'telegram', 'failed',
            left(regexp_replace(coalesce(sqlerrm, 'unknown'),
                                '[0-9]{8,}:[A-Za-z0-9_-]{30,}', '[redacted]', 'g'), 200));
  end;

  return new;
end;
$fn$;

drop trigger if exists trg_admin_notification_telegram on public.admin_notifications;
create trigger trg_admin_notification_telegram
  after insert on public.admin_notifications
  for each row execute function public.admin_notification_telegram();

revoke all on function public.admin_notification_telegram() from public, anon, authenticated;

commit;
