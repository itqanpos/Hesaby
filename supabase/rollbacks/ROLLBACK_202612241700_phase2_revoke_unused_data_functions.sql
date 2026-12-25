-- ROLLBACK_202612241700_phase2_revoke_unused_data_functions.sql
--
-- تراجع منفصل: بيرجّع `execute` لـ`authenticated` على نفس الـ13 دالة.

begin;

grant execute on function public.add_payment_atomic(p_payment jsonb) to authenticated;
grant execute on function public.company_backup_restore(p_company_id uuid, p_payload jsonb, p_debug boolean) to authenticated;
grant execute on function public.company_backup_restore_begin(p_company_id uuid, p_manifest jsonb, p_debug boolean) to authenticated;
grant execute on function public.company_backup_restore_chunk(p_job_id uuid, p_tables jsonb, p_company_id uuid, p_limit integer, p_offset integer, p_debug boolean) to authenticated;
grant execute on function public.company_backup_restore_delete_chunk(p_job_id uuid, p_tables text[], p_company_id uuid, p_debug boolean) to authenticated;
grant execute on function public.create_admin_notification(p_title text, p_message text, p_type text, p_action_url text) to authenticated;
grant execute on function public.create_invoice_atomic(p_invoice jsonb) to authenticated;
grant execute on function public.create_my_tenant(p_tenant_name text) to authenticated;
grant execute on function public.hesaby_reset_demo() to authenticated;
grant execute on function public.next_sequence(p_name text) to authenticated;
grant execute on function public.rebuild_inventory_balances(p_company_id uuid) to authenticated;
grant execute on function public.register_device_token(p_token text, p_platform text, p_app text) to authenticated;
grant execute on function public.stock_record_negative(p_movement stock_movements, p_shortfall numeric, p_warehouse_id uuid) to authenticated;

commit;
