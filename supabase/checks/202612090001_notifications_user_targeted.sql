-- ============================================================================
-- Checks : 202612090001_notifications_user_targeted.sql
-- Read-only. Nothing here writes. Run after the migration.
-- ============================================================================

-- الجزء أ — فحص قراءة فقط قبل التغيير (شغّله وابعتلي النتيجة)
-- ════════════════════════════════════════════════════════════════════════════

-- أ1) أعمدة notifications الحالية (متوقع: مفيش user_id قبل التنفيذ)
select column_name, data_type, is_nullable
  from information_schema.columns
 where table_schema = 'public' and table_name = 'notifications'
 order by ordinal_position;

-- أ2) أعمدة sales_reps (لازم يكون فيها user_id — الكود بيقرأها بالفعل)
select column_name, data_type, is_nullable
  from information_schema.columns
 where table_schema = 'public' and table_name = 'sales_reps'
 order by ordinal_position;

-- أ3) كل مندوب مربوط بمستخدم Auth ولا لأ، وكام مندوب في كل شركة
select count(*)                                                as reps_total,
       count(*) filter (where r.user_id is not null)            as reps_with_user,
       count(*) filter (where u.id is not null)                 as reps_with_real_auth_user,
       count(distinct r.company_id)                             as companies
  from public.sales_reps r
  left join auth.users u on u.id = r.user_id;

-- أ4) قيم status الحقيقية في custody_stock_requests (عشان نتأكد من المفردات)
select status, count(*) as n
  from public.custody_stock_requests
 group by status
 order by n desc;

-- أ5) هل notifications جوه publication بتاعة Realtime دلوقتي؟
select tablename
  from pg_publication_tables
 where pubname = 'supabase_realtime' and schemaname = 'public'
 order by tablename;


-- ════════════════════════════════════════════════════════════════════════════

-- الجزء ج — فحص قراءة فقط بعد التنفيذ
-- ════════════════════════════════════════════════════════════════════════════

-- ج1) العمود اتضاف؟
select column_name, data_type, is_nullable
  from information_schema.columns
 where table_schema = 'public' and table_name = 'notifications'
   and column_name = 'user_id';

-- ج2) الدوال الجديدة موجودة؟ والقديمة لسه شغالة؟
select p.oid::regprocedure::text as signature,
       p.prosecdef               as security_definer,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_can_execute
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in (
     'notify_user',
     'notify_company',
     'notify_stock_request_status',
     'my_notifications',
     'my_unread_notification_count',
     'mark_notification_read',
     'mark_all_notifications_read'
   )
 order by p.proname;

-- ج3) التريجرات متركبة وشغالة؟
select c.relname   as table_name,
       t.tgname    as trigger_name,
       p.proname   as function_name,
       t.tgenabled as enabled
  from pg_trigger t
  join pg_class     c on c.oid = t.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
  join pg_proc      p on p.oid = t.tgfoid
 where n.nspname = 'public'
   and not t.tgisinternal
   and c.relname in ('custody_stock_requests', 'inventory_balances')
 order by c.relname, t.tgname;

-- ج4) السياسات
select tablename, policyname, cmd, roles
  from pg_policies
 where schemaname = 'public'
   and tablename in ('notifications', 'notification_reads')
 order by tablename, policyname;

-- ج5) Realtime
select tablename
  from pg_publication_tables
 where pubname = 'supabase_realtime' and schemaname = 'public'
 order by tablename;


-- ----------------------------------------------------------------------------
-- ج6) اختبار ذاتي غير مدمّر لـ notify_user.
--     بيكتب إشعار تجريبي جوه معاملة فرعية (بلوك DO) وبعدين يرمي خطأ متعمّد
--     بيتلقط في نفس البلوك، فالكتابة بترجع لوحدها ومابتفضلش ومابترجعش حاجة
--     تانية معاها. لو مفيش ولا مندوب مربوط بمستخدم، بيطبع NOTICE وبيعدي.
--     الاستعلام اللي بعده بيتأكد إن مفيش أي صف اختبار فاضل.
-- ----------------------------------------------------------------------------
do $$
declare
  v_company uuid;
  v_user    uuid;
  v_id      uuid;
begin
  select r.company_id, r.user_id
    into v_company, v_user
    from public.sales_reps r
   where r.user_id is not null
   limit 1;

  if v_user is null then
    raise notice 'اختبار notify_user ماتنفذش: مفيش مندوب مربوط بمستخدم Auth';
    return;
  end if;

  v_id := public.notify_user(
    p_company_id => v_company,
    p_user_id    => v_user,
    p_type       => 'selftest',
    p_severity   => 'info',
    p_title      => 'اختبار إشعار شخصي',
    p_body       => 'الصف ده بيترجع تلقائياً',
    p_route      => null,
    p_entity_id  => null,
    p_dedupe_key => 'selftest:' || gen_random_uuid()::text
  );

  raise notice 'اختبار notify_user نجح: الإشعار التجريبي % وبيترجع حالاً', v_id;

  -- رجوع متعمد: بيلغي كتابة البلوك ده بس
  raise exception 'selftest rollback' using errcode = 'P0001';
exception
  when sqlstate 'P0001' then
    null;   -- متوقع، والصف اترجع
end;
$$;

select count(*) as selftest_rows_left
  from public.notifications
 where type = 'selftest';


-- ----------------------------------------------------------------------------
-- ج7) بعد ما تعمل طلب توريد من تطبيق المندوب وتعتمده من Hesaby، شغّل ده:
--     لازم يظهر صف واحد على الأقل بـ user_id مليان.
-- ----------------------------------------------------------------------------
select n.created_at,
       n.user_id,
       n.type,
       n.severity,
       n.title,
       n.body,
       n.route,
       (select count(*) from public.notification_reads r where r.notification_id = n.id) as read_count
  from public.notifications n
 where n.user_id is not null
 order by n.created_at desc
 limit 10;

-- ----------------------------------------------------------------------------
-- نهاية الملف.
-- ----------------------------------------------------------------------------
