-- ============================================================================
-- 202612120046_app_releases_app_column.sql
--
-- `app_releases` بيتخدم دلوقتي تطبيق واحد بس (حسابي). مع تطبيق المندوب،
-- إصدار المندوب لو اتسجل في نفس الجدول من غير عمود يميّزه:
--   * هيظهر في تاب «الإصدارات» بتاع حسابي كأنه إصداره.
--   * وتريجر `notify_app_release` (ميجريشن 040) هيبعت إشعار `app_update`
--     **لكل الشركات** — يعني مستخدمي حسابي هياخدوا إشعار تحديث لتطبيق
--     مش بتاعهم.
--
-- اللي الملف ده بيعمله:
--   1) عمود `app` على `app_releases` بقيمتين `hesaby` / `rep`، والافتراضي
--      `hesaby` عشان كل الصفوف الموجودة تفضل زي ما هي.
--   2) قيد CHECK + فهرس (app, build_number desc) للقراءة السريعة.
--   3) إعادة كتابة `notify_app_release` عشان تحدد الجمهور من `app`:
--      - `hesaby` → كل الشركات (زي الأول بالحرف).
--      - `rep`    → الشركات اللي عندها مندوب واحد على الأقل في `sales_reps`،
--                   لأن دول بس اللي بيستخدموا التطبيق ده.
--      ومفتاح التكرار بقى فيه التطبيق، فإصدار مندوب برقم بناء 5 مش بيتعارض
--      مع إصدار حسابي برقم 5.
--
-- مفيش تغيير في أي جدول تاني، ولا في أي دالة تانية، ولا في الصلاحيات.
-- ============================================================================

begin;

alter table public.app_releases
  add column if not exists app text not null default 'hesaby';

alter table public.app_releases
  drop constraint if exists app_releases_app_valid;

alter table public.app_releases
  add constraint app_releases_app_valid check (app in ('hesaby', 'rep'));

create index if not exists app_releases_app_build_idx
  on public.app_releases (app, build_number desc);

create or replace function public.notify_app_release()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_app   text := coalesce(nullif(btrim(coalesce(new.app, '')), ''), 'hesaby');
  v_url   text := nullif(btrim(coalesce(new.download_url, '')), '');
  v_title text;
  v_body  text;
  v_key   text;
  r       record;
begin
  -- صف من غير رقم بناء صالح مش خبر لحد.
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

  if v_url is not null then
    v_body := v_body || ' · ' || v_url;
  end if;

  -- notifications.body محدود بـ1000 حرف.
  v_body := left(v_body, 950);

  -- المفتاح فيه التطبيق: إصدار مندوب رقم 5 مش بيتعارض مع حسابي رقم 5.
  v_key := 'app_release:' || v_app || ':' || new.build_number::text;

  if v_app = 'rep' then
    -- تطبيق المندوب يهم الشركات اللي عندها مندوبين مسجلين بس.
    for r in
      select distinct sr.company_id
        from public.sales_reps sr
       where sr.company_id is not null
    loop
      perform public.notify_company(
        r.company_id,
        'app_update',
        'info',
        v_title,
        v_body,
        null,
        new.id,
        v_key
      );
    end loop;
  else
    for r in select c.id as company_id from public.companies c loop
      perform public.notify_company(
        r.company_id,
        'app_update',
        'info',
        v_title,
        v_body,
        null,
        new.id,
        v_key
      );
    end loop;
  end if;

  return new;
exception
  when others then
    -- إشعار مايفشّلش تسجيل الإصدار اللي سبّبه.
    return new;
end;
$function$;

comment on function public.notify_app_release() is
  'Announces a new app_releases row as one company-wide app_update notification. Audience comes from app_releases.app: hesaby -> every company, rep -> companies with at least one sales rep. Swallows its own errors so saving a release is never blocked.';

revoke all on function public.notify_app_release() from public;
revoke all on function public.notify_app_release() from anon;
revoke all on function public.notify_app_release() from authenticated;

commit;

-- ============================================================================
-- تحقّق بعد التنفيذ (قراءة بس):
--
--   select column_name, data_type, column_default, is_nullable
--     from information_schema.columns
--    where table_schema='public' and table_name='app_releases' and column_name='app';
--
--   select conname, pg_get_constraintdef(oid)
--     from pg_constraint
--    where conrelid='public.app_releases'::regclass and conname='app_releases_app_valid';
--
--   select app, count(*) from public.app_releases group by app;
-- ============================================================================
