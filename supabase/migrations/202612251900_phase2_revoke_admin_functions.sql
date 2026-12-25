-- 202612251900_phase2_revoke_admin_functions.sql
--
-- التحصين — المرحلة ٢، الخطوة ٣: تقفيل 27 دالة `admin_*` على `authenticated`.
--
-- القرار (٢٥ ديسمبر): لوحة الإدارة اللي يستخدمها محمد هي شاشات المنصة **جوه
-- التطبيق**؛ مفيش لوحة خارجية. فالسؤال بقى يجيبه الكود مش حد.
--
-- الأدلة، كلها من تصدير الحي (24 ديسمبر) + التلات ريبوهات:
--   • `SECURITY DEFINER` = true، و`proacl` فيه `authenticated=X`.
--   • صفر نداء من Hesaby: مفيش اسم منهم في أي rpc في `lib` (كل أسماء الـrpc
--     حرفية — مفيش نداء باسم محسوب)، وصفر في `supabase/functions`.
--   • صفر نداء من hesabi_sales_rep (بحث على `origin/main`).
--   • صفر نداء من SQL: كل واحدة إشارتها الوحيدة سطر تعريفها.
--   • صفر إشارة في أي RLS policy (351) أو أي default لعمود (347).
--   • مش دالة تريجر (تقاطع مع 170 تريجر = 0).
--
-- اللي بيتغيّر: `execute` لـ`authenticated` بس. `service_role` و`postgres`
-- زي ما هم (ومحمد كـowner في SQL Editor مش متأثر)، `prosecdef` ثابت، وأجسام
-- الدوال ما اتلمستش. لو أي دالة طلع إن التطبيق بيناديها بعدين، التراجع
-- موجود في ملف منفصل.
--
-- تراجع: supabase/rollbacks/ROLLBACK_202612251900_phase2_revoke_admin_functions.sql

begin;

revoke execute on function public.admin_campaign_send(p_title text, p_body text, p_audience text, p_company_ids uuid[], p_user_ids uuid[], p_type text, p_severity text, p_route text) from authenticated;
revoke execute on function public.admin_device_elevate(p_token text) from authenticated;
revoke execute on function public.admin_gateway_save(p_gateway_id text, p_mode text, p_is_enabled boolean, p_public_config jsonb, p_reason text) from authenticated;
revoke execute on function public.admin_gateway_secret_clear(p_gateway_id text, p_mode text, p_secret_name text, p_reason text) from authenticated;
revoke execute on function public.admin_gateway_secret_set(p_gateway_id text, p_mode text, p_secret_name text, p_secret_value text, p_reason text) from authenticated;
revoke execute on function public.admin_gateway_test_start(p_gateway_id text, p_mode text) from authenticated;
revoke execute on function public.admin_mfa_clear_unverified() from authenticated;
revoke execute on function public.admin_mfa_recovery_generate() from authenticated;
revoke execute on function public.admin_mfa_recovery_use(p_code text) from authenticated;
revoke execute on function public.admin_notification_mark_all_read() from authenticated;
revoke execute on function public.admin_notification_mark_read(p_ids uuid[]) from authenticated;
revoke execute on function public.admin_payment_attempt_create(p_company_id uuid, p_plan_row_id uuid, p_gateway_id text, p_mode text, p_reason text) from authenticated;
revoke execute on function public.admin_plan_save(p_id uuid, p_payload jsonb, p_reason text) from authenticated;
revoke execute on function public.admin_platform_setting_set(p_key text, p_value jsonb, p_reason text) from authenticated;
revoke execute on function public.admin_renew_subscription(p_company_id uuid, p_plan_id uuid, p_plan_name text, p_amount numeric, p_expiry_date timestamp with time zone, p_tier text, p_ticket_id uuid) from authenticated;
revoke execute on function public.admin_rep_set_active(p_sales_rep_id uuid, p_active boolean, p_reason text) from authenticated;
revoke execute on function public.admin_support_grant(p_company_id uuid, p_reason text, p_minutes integer) from authenticated;
revoke execute on function public.admin_terminate_session(p_session_id uuid) from authenticated;
revoke execute on function public.admin_terminate_user_sessions(p_user_id uuid) from authenticated;
revoke execute on function public.admin_ticket_reply(p_ticket_id uuid, p_body text, p_is_internal boolean) from authenticated;
revoke execute on function public.admin_trusted_device_create(p_label text) from authenticated;
revoke execute on function public.admin_trusted_device_revoke(p_device_id uuid, p_reason text) from authenticated;
revoke execute on function public.admin_trusted_devices_revoke_all(p_reason text) from authenticated;
revoke execute on function public.admin_upsert_staff(p_user_id uuid, p_role_id text, p_is_active boolean, p_notes text) from authenticated;
revoke execute on function public.admin_upsert_treasury(p_company_id uuid, p_payload jsonb) from authenticated;
revoke execute on function public.admin_upsert_warehouse(p_company_id uuid, p_payload jsonb) from authenticated;
revoke execute on function public.admin_user_set_disabled(p_user_id uuid, p_disable boolean, p_reason text) from authenticated;

-- ----------------------------------------------------------------------------
-- تحقق
-- ----------------------------------------------------------------------------
do $$
declare
  v_auth    int;
  v_service int;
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
begin
  select count(*) into v_auth
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = any (v_names)
     and has_function_privilege('authenticated', p.oid, 'execute');
  if v_auth <> 0 then
    raise exception '202612251900: لسه فيه % دالة متاحة لـauthenticated', v_auth;
  end if;

  select count(*) into v_service
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = any (v_names)
     and has_function_privilege('service_role', p.oid, 'execute');
  if v_service < array_length(v_names, 1) then
    raise exception '202612251900: service_role فقد صلاحية على % دالة',
      array_length(v_names, 1) - v_service;
  end if;
end $$;

commit;
