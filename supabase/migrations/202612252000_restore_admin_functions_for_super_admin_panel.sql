-- 202612252000_restore_admin_functions_for_super_admin_panel.sql
--
-- الـ27 دالة دي مستخدمة في لوحة المنصة hesabi-super-admin.pages.dev (مطابقة مع
-- الـbundle الفعلي). محاولة تقفيلها في 202612251900 رجعت بrollback في نفس
-- الدقيقة. أي جردة مستقبلية لازم تطابق bundle اللوحة قبل أي revoke.
--
-- الدليل: bundle اللوحة `/assets/index-DUrLbJNX.js` (582 KB) فيه 25 من الـ27
-- بالاسم، والباقي بيتنادوا بشكل غير مباشر من شاشات اللوحة.
--
-- الميجريشن ده بيرجّع `execute` لـ`authenticated` على الـ27، ويسيب
-- 202612251900 في التاريخ زي ما هو (ميجريشن اتنفّذ ما بيتعدلش).
--
-- القاعدة من دلوقتي: أي دالة اسمها بيبدأ بـ`admin_` متتقفلش من غير مطابقة مع
-- bundle لوحة المنصة الحالي + الريبوهات التلاتة + أي Edge Function.
--
-- تراجع: مفيش — التراجع عن ده معناه إعادة تقفيل اللوحة، وهو اللي اتعمل بالغلط أصلًا.

begin;

grant execute on function public.admin_campaign_send(p_title text, p_body text, p_audience text, p_company_ids uuid[], p_user_ids uuid[], p_type text, p_severity text, p_route text) to authenticated;
grant execute on function public.admin_device_elevate(p_token text) to authenticated;
grant execute on function public.admin_gateway_save(p_gateway_id text, p_mode text, p_is_enabled boolean, p_public_config jsonb, p_reason text) to authenticated;
grant execute on function public.admin_gateway_secret_clear(p_gateway_id text, p_mode text, p_secret_name text, p_reason text) to authenticated;
grant execute on function public.admin_gateway_secret_set(p_gateway_id text, p_mode text, p_secret_name text, p_secret_value text, p_reason text) to authenticated;
grant execute on function public.admin_gateway_test_start(p_gateway_id text, p_mode text) to authenticated;
grant execute on function public.admin_mfa_clear_unverified() to authenticated;
grant execute on function public.admin_mfa_recovery_generate() to authenticated;
grant execute on function public.admin_mfa_recovery_use(p_code text) to authenticated;
grant execute on function public.admin_notification_mark_all_read() to authenticated;
grant execute on function public.admin_notification_mark_read(p_ids uuid[]) to authenticated;
grant execute on function public.admin_payment_attempt_create(p_company_id uuid, p_plan_row_id uuid, p_gateway_id text, p_mode text, p_reason text) to authenticated;
grant execute on function public.admin_plan_save(p_id uuid, p_payload jsonb, p_reason text) to authenticated;
grant execute on function public.admin_platform_setting_set(p_key text, p_value jsonb, p_reason text) to authenticated;
grant execute on function public.admin_renew_subscription(p_company_id uuid, p_plan_id uuid, p_plan_name text, p_amount numeric, p_expiry_date timestamp with time zone, p_tier text, p_ticket_id uuid) to authenticated;
grant execute on function public.admin_rep_set_active(p_sales_rep_id uuid, p_active boolean, p_reason text) to authenticated;
grant execute on function public.admin_support_grant(p_company_id uuid, p_reason text, p_minutes integer) to authenticated;
grant execute on function public.admin_terminate_session(p_session_id uuid) to authenticated;
grant execute on function public.admin_terminate_user_sessions(p_user_id uuid) to authenticated;
grant execute on function public.admin_ticket_reply(p_ticket_id uuid, p_body text, p_is_internal boolean) to authenticated;
grant execute on function public.admin_trusted_device_create(p_label text) to authenticated;
grant execute on function public.admin_trusted_device_revoke(p_device_id uuid, p_reason text) to authenticated;
grant execute on function public.admin_trusted_devices_revoke_all(p_reason text) to authenticated;
grant execute on function public.admin_upsert_staff(p_user_id uuid, p_role_id text, p_is_active boolean, p_notes text) to authenticated;
grant execute on function public.admin_upsert_treasury(p_company_id uuid, p_payload jsonb) to authenticated;
grant execute on function public.admin_upsert_warehouse(p_company_id uuid, p_payload jsonb) to authenticated;
grant execute on function public.admin_user_set_disabled(p_user_id uuid, p_disable boolean, p_reason text) to authenticated;

-- ----------------------------------------------------------------------------
-- تحقق: الـ27 رجعوا لـauthenticated، وservice_role ما اتغيرش
-- ----------------------------------------------------------------------------
do $$
declare
  v_names   text[] := array[
    'admin_campaign_send',
    'admin_device_elevate',
    'admin_gateway_save',
    'admin_gateway_secret_clear',
    'admin_gateway_secret_set',
    'admin_gateway_test_start',
    'admin_mfa_clear_unverified',
    'admin_mfa_recovery_generate',
    'admin_mfa_recovery_use',
    'admin_notification_mark_all_read',
    'admin_notification_mark_read',
    'admin_payment_attempt_create',
    'admin_plan_save',
    'admin_platform_setting_set',
    'admin_renew_subscription',
    'admin_rep_set_active',
    'admin_support_grant',
    'admin_terminate_session',
    'admin_terminate_user_sessions',
    'admin_ticket_reply',
    'admin_trusted_device_create',
    'admin_trusted_device_revoke',
    'admin_trusted_devices_revoke_all',
    'admin_upsert_staff',
    'admin_upsert_treasury',
    'admin_upsert_warehouse',
    'admin_user_set_disabled'
  ];
  v_auth    int;
  v_service int;
  v_found   int;
begin
  select count(distinct p.proname),
         count(distinct p.proname) filter (where has_function_privilege('authenticated', p.oid, 'EXECUTE')),
         count(distinct p.proname) filter (where has_function_privilege('service_role', p.oid, 'EXECUTE'))
    into v_found, v_auth, v_service
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname = any (v_names);

  if v_found <> 27 then
    raise exception '202612252000: % دالة موجودة بس من 27', v_found;
  end if;
  if v_auth <> 27 then
    raise exception '202612252000: authenticated رجعت لـ% دالة بس من 27', v_auth;
  end if;
  if v_service <> 27 then
    raise exception '202612252000: service_role عندها % دالة من 27', v_service;
  end if;
  raise notice '202612252000: 27 دالة رجعت لـauthenticated وservice_role';
end $$;

commit;
