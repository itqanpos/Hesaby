-- ============================================================================
-- 202701010001_notifications_app_scope.sql
--
-- كل تطبيق يشوف إشعاراته بس.
--
-- المشكلة: حسابي وتطبيق المندوب على نفس القاعدة ونفس جدول notifications.
-- تريجر notify_app_release بيكتب إشعار app_update لكل شركة (أو لكل شركة
-- عندها مندوب، لو الإصدار إصدار مندوب)، وmy_notifications مابتعرفش التطبيق
-- أصلاً — فمندوب فاتح تطبيق المندوب بيلاقي «تحديث جديد متوفر» بتاع حسابي،
-- ولو دوس عليه كان بينزّل APK حسابي.
--
-- الحل:
--   1) عمود notifications.app. NULL = الإشعار يخص التطبيقين (كل الإشعارات
--      الحالية ما عدا التحديثات)، و'hesaby' / 'rep' = تطبيق واحد بس.
--   2) تريجر التحديث بيختم صف كل شركة بتطبيق الإصدار (app_releases.app).
--   3) دالتين قراءة جديدتين بمعامل p_app: my_notifications_app و
--      my_unread_notification_count_app.
--
-- ليه دالتين جديدتين بدل تعديل القدام: زيادة معامل بـdefault بتعمل overload
-- جديد، والنداء القديم بـ3 معاملات يبقى ملتبس وPostgREST يرفضه — يعني تطبيق
-- حسابي الشغال كان هيقف. الأسماء الجديدة بتسيب القديم زي ما هو بالحرف،
-- وتطبيق المندوب بينادي الجديد ويرجع للقديم لو لسه ما اتنفذش.
--
-- مفيش حذف ولا تغيير في أي دالة قديمة، ولا في RLS، ولا في الصلاحيات
-- الموجودة. idempotent: add column if not exists + create or replace.
-- ============================================================================

begin;

-- ============================================================================
-- 1) العمود + تعبئة الصفوف القديمة
-- ============================================================================

alter table public.notifications
  add column if not exists app text;

comment on column public.notifications.app is
  'التطبيق اللي الإشعار بيخصه: hesaby أو rep. NULL = يظهر في التطبيقين (كل الإشعارات غير التحديثات). إشعارات app_update بتاخد القيمة من app_releases.app.';

-- إشعارات التحديث القديمة: تطبيقها معروف من الإصدار اللي بتشاور عليه.
update public.notifications n
   set app = coalesce(a.app, 'hesaby')
  from public.app_releases a
 where a.id = n.entity_id
   and n.type = 'app_update'
   and n.app is null;

create index if not exists notifications_company_app_created_idx
  on public.notifications (company_id, app, created_at desc);


-- ============================================================================
-- 2) تريجر إشعار التحديث: يختم الصف بتطبيق الإصدار
--
-- نفس منطق ميجريشن 202612120046 (hesaby = كل الشركات، rep = الشركات اللي
-- عندها مندوب)، وزيادة واحدة: بعد كل notify_company بنكتب app على الصف.
-- ============================================================================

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

      -- الصف بيخص تطبيق المندوب بس.
      update public.notifications
         set app = v_app
       where company_id = r.company_id
         and dedupe_key = v_key
         and app is null;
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

      update public.notifications
         set app = v_app
       where company_id = r.company_id
         and dedupe_key = v_key
         and app is null;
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
  'Announces a new app_releases row as one company-wide app_update notification stamped with that release''s app. Audience: hesaby -> every company, rep -> companies with at least one sales rep. Swallows its own errors so saving a release is never blocked.';

revoke all on function public.notify_app_release() from public;
revoke all on function public.notify_app_release() from anon;
revoke all on function public.notify_app_release() from authenticated;


-- ============================================================================
-- 3) قراءة الصندوق لتطبيق واحد
-- ============================================================================

create or replace function public.my_notifications_app(
  p_company_id  uuid default null,
  p_limit       integer default 50,
  p_only_unread boolean default false,
  p_app         text default null
)
returns table (
  id         uuid,
  company_id uuid,
  type       text,
  severity   text,
  title      text,
  body       text,
  route      text,
  entity_id  uuid,
  created_at timestamptz,
  is_read    boolean
)
language sql
stable
set search_path = public, auth
as $$
  select n.id,
         n.company_id,
         n.type,
         n.severity,
         n.title,
         n.body,
         n.route,
         n.entity_id,
         n.created_at,
         (r.notification_id is not null) as is_read
    from public.notifications n
    left join public.notification_reads r
      on r.notification_id = n.id
     and r.user_id = auth.uid()
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = auth.uid())
     -- الإشعار العام (app = null) بيظهر في التطبيقين؛ إشعار التطبيق لغيره بس.
     and (p_app is null or n.app is null or n.app = p_app)
     and r.dismissed_at is null
     and (p_only_unread is not true or r.notification_id is null)
   order by n.created_at desc
   limit least(greatest(coalesce(p_limit, 50), 1), 200);
$$;

comment on function public.my_notifications_app(uuid, integer, boolean, text) is
  'Inbox of one app: like my_notifications, but rows stamped with another app are left out. p_app null = no app filter.';

revoke all on function public.my_notifications_app(uuid, integer, boolean, text) from public;
revoke all on function public.my_notifications_app(uuid, integer, boolean, text) from anon;
grant execute on function public.my_notifications_app(uuid, integer, boolean, text) to authenticated;

create or replace function public.my_unread_notification_count_app(
  p_company_id uuid default null,
  p_app        text default null
)
returns integer
language sql
stable
set search_path = public, auth
as $$
  select count(*)::integer
    from public.notifications n
   where (p_company_id is null or n.company_id = p_company_id)
     -- إشعار موجّه لموظف تاني مش بيتحسب للمستخدم ده (زي my_notifications_app).
     and (n.user_id is null or n.user_id = auth.uid())
     and (p_app is null or n.app is null or n.app = p_app)
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = auth.uid()
     );
$$;

comment on function public.my_unread_notification_count_app(uuid, text) is
  'Unread count for one app (see my_notifications_app). Same number the app''s own inbox shows, so the badge never counts rows the app hides.';

revoke all on function public.my_unread_notification_count_app(uuid, text) from public;
revoke all on function public.my_unread_notification_count_app(uuid, text) from anon;
grant execute on function public.my_unread_notification_count_app(uuid, text) to authenticated;

commit;

-- ============================================================================
-- تحقّق بعد التنفيذ (قراءة بس):
--
--   select app, type, count(*) from public.notifications group by 1,2 order by 1,2;
--
--   -- لازم يرجّع إشعارات المندوب بس:
--   select count(*) from public.my_notifications_app('<company-id>', 50, false, 'rep');
--
--   -- ولازم يرجّع نفس رقم القايمة:
--   select public.my_unread_notification_count_app('<company-id>', 'rep');
-- ============================================================================
