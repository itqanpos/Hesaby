-- ============================================================================
-- Migration : 202612120040_app_release_notifications.sql
-- Purpose   : Announce every new app release to every company: one in-app
--             notification (bell + inbox) and, through the existing push
--             pipeline, one push to the users' phones.
--
-- Context
--   public.app_releases is the table the in-app update banner already reads
--   (lib/shared/widgets/update_available_banner.dart). Adding a row there
--   changes the banner only: nothing reaches the bell, the notifications
--   inbox, or the phone. This migration adds a single AFTER INSERT trigger
--   that writes one company-wide notification per company through the
--   existing public.notify_company(...) writer.
--
--   That insert fires the existing trg_notify_send_push trigger on
--   public.notifications, which calls the send-push Edge Function. So the push
--   needs no new secret, key, Firebase project or dashboard step.
--
-- Scope
--   No new table, no column change, no RLS change, no secret. It does not
--   touch notify_send_push, send-push or anything that carries a key.
--
-- Safety
--   The trigger swallows its own errors: a failed notification can never
--   block saving a release. Duplicates are stopped by the existing
--   (company_id, dedupe_key) unique index, so the same build number announced
--   twice stays one notification per company.
-- ============================================================================


create or replace function public.notify_app_release()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_url   text := nullif(btrim(coalesce(new.download_url, '')), '');
  v_title text;
  v_body  text;
  v_key   text;
  r       record;
begin
  -- A row without a usable build number cannot be compared with an installed
  -- build, so it is not news for anyone.
  if new.build_number is null or new.build_number <= 0 then
    return new;
  end if;

  v_title := (case when coalesce(new.is_mandatory, false)
                   then 'تحديث إجباري: الإصدار '
                   else 'تحديث جديد متوفر: الإصدار ' end)
             || coalesce(new.version_name, new.build_number::text);

  v_body := coalesce(
    nullif(btrim(coalesce(new.release_notes, '')), ''),
    'اضغط لتحميل التحديث الجديد.'
  );

  -- The direct download link travels with the notification when one is set.
  if v_url is not null then
    v_body := v_body || ' · ' || v_url;
  end if;

  -- notifications.body is capped at 1000 characters.
  v_body := left(v_body, 950);

  v_key := 'app_release:' || new.build_number::text;

  for r in select c.id from public.companies c loop
    perform public.notify_company(
      r.id,
      'app_update',
      'info',
      v_title,
      v_body,
      null,          -- no in-app route: the app opens the update dialog
      new.id,        -- entity_id = the app_releases row
      v_key
    );
  end loop;

  return new;
exception
  when others then
    -- A notification must never fail the release insert that caused it.
    return new;
end;
$$;

comment on function public.notify_app_release() is
  'Announces a new app_releases row to every company as one company-wide notification (type app_update). That insert fires the existing push trigger, so users also get a push. Swallows its own errors so saving a release is never blocked.';

revoke all on function public.notify_app_release() from public;
revoke all on function public.notify_app_release() from anon;
revoke all on function public.notify_app_release() from authenticated;


drop trigger if exists notify_app_release on public.app_releases;

create trigger notify_app_release
after insert on public.app_releases
for each row
execute function public.notify_app_release();


-- ============================================================================
-- Post-run check (run these after the migration, then reload the schema cache)
-- ============================================================================
-- 1) The trigger is in place:
--      select tgname, tgenabled from pg_trigger
--       where tgrelid = 'public.app_releases'::regclass and not tgisinternal;
--
-- 2) Add a release the way the admin panel does, then look at the result:
--      insert into public.app_releases (version_name, build_number, release_notes, download_url)
--      values ('1.0.8', 235, 'إصلاحات الوردية والتقارير والطباعة',
--              'https://github.com/itqanpos/Hesaby/releases/download/apk-latest/hesabi.apk');
--
--      select company_id, title, body, created_at
--        from public.notifications where type = 'app_update'
--       order by created_at desc limit 10;
--
-- 3) The push went out (pg_net keeps the Edge Function's answer):
--      select status_code, content, created
--        from net._http_response order by created desc limit 3;
--    A good answer looks like {"sent":2,"failed":0,"removed":0,...}.
--
-- 4) Clean up the test row if you added one:
--      delete from public.notifications where type = 'app_update';
--      delete from public.app_releases where build_number = 235 and version_name = '1.0.8';
