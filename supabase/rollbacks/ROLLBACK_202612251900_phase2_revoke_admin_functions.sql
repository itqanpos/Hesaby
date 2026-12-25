-- ROLLBACK_202612251900_phase2_revoke_admin_functions.sql
--
-- تراجع منفصل: بيرجّع `execute` لـ`authenticated` على نفس الـ27 دالة.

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

commit;
