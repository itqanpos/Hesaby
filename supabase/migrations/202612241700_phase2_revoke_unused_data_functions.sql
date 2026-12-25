-- 202612241700_phase2_revoke_unused_data_functions.sql
--
-- التحصين — المرحلة ٢، الخطوة ٢: تقفيل 13 دالة بيانات مش مستخدمة على
-- `authenticated`.
--
-- الأدلة، من تصدير الحي (24 ديسمبر) + التلات ريبوهات:
--   • `SECURITY DEFINER` = true، و`proacl` فيه `authenticated=X`.
--   • صفر نداء من Hesaby: مفيش اسم منهم في أي rpc في `lib` (كل الأسماء
--     حرفية — مفيش نداء باسم محسوب)، ولا في أي Edge Function.
--   • صفر نداء من hesabi_sales_rep: بحث في `lib` على الفرع main — صفر.
--   • صفر نداء من SQL: كل واحدة عندها إشارة واحدة في نسخة دوال الحي، وهي
--     سطر تعريفها نفسه. مفيش دالة تانية بتناديها.
--   • صفر إشارة في أي RLS policy (351 سياسة) أو أي قيمة افتراضية لعمود
--     (347 عمود).
--   • مش دالة تريجر (تقاطع مع 170 تريجر = 0).
--
-- **مستثنيين بقرار (بيناديهم تطبيق المناديب hesabi_sales_rep):**
--   • `create_rep_visit_v2` — queued_write.dart، operation_senders.dart
--   • `get_rep_visit_plan` — visits_repository.dart
--   • `create_stock_request` — custody_repository.dart، queued_write.dart،
--     operation_senders.dart
--
-- ملاحظة: `get_my_tenant_id` و`get_my_tenant` **مش** في القايمة: مستخدمين في
-- السياسات (13 و16 مرة) و`authenticated` لازم يفضل قادر يناديهم.
--
-- اللي بيتغيّر: `execute` لـ`authenticated` بس. `service_role` و`postgres`
-- زي ما هم، و`prosecdef` ثابت، وأجسام الدوال ما اتلمستش.
--
-- تراجع: supabase/rollbacks/ROLLBACK_202612241700_phase2_revoke_unused_data_functions.sql

begin;

revoke execute on function public.add_payment_atomic(p_payment jsonb) from authenticated;
revoke execute on function public.company_backup_restore(p_company_id uuid, p_payload jsonb, p_debug boolean) from authenticated;
revoke execute on function public.company_backup_restore_begin(p_company_id uuid, p_manifest jsonb, p_debug boolean) from authenticated;
revoke execute on function public.company_backup_restore_chunk(p_job_id uuid, p_tables jsonb, p_company_id uuid, p_limit integer, p_offset integer, p_debug boolean) from authenticated;
revoke execute on function public.company_backup_restore_delete_chunk(p_job_id uuid, p_tables text[], p_company_id uuid, p_debug boolean) from authenticated;
revoke execute on function public.create_admin_notification(p_title text, p_message text, p_type text, p_action_url text) from authenticated;
revoke execute on function public.create_invoice_atomic(p_invoice jsonb) from authenticated;
revoke execute on function public.create_my_tenant(p_tenant_name text) from authenticated;
revoke execute on function public.hesaby_reset_demo() from authenticated;
revoke execute on function public.next_sequence(p_name text) from authenticated;
revoke execute on function public.rebuild_inventory_balances(p_company_id uuid) from authenticated;
revoke execute on function public.register_device_token(p_token text, p_platform text, p_app text) from authenticated;
revoke execute on function public.stock_record_negative(p_movement stock_movements, p_shortfall numeric, p_warehouse_id uuid) from authenticated;

-- ----------------------------------------------------------------------------
-- تحقق: اتشالت من authenticated، وفضلت لـservice_role
-- ----------------------------------------------------------------------------
do $$
declare
  v_auth    int;
  v_service int;
  v_names   text[] := array[
    'add_payment_atomic',
    'company_backup_restore',
    'company_backup_restore_begin',
    'company_backup_restore_chunk',
    'company_backup_restore_delete_chunk',
    'create_admin_notification',
    'create_invoice_atomic',
    'create_my_tenant',
    'hesaby_reset_demo',
    'next_sequence',
    'rebuild_inventory_balances',
    'register_device_token',
    'stock_record_negative'
  ];
begin
  select count(*) into v_auth
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname = any (v_names)
     and has_function_privilege('authenticated', p.oid, 'execute');

  if v_auth <> 0 then
    raise exception '202612241700: لسه فيه % دالة متاحة لـauthenticated', v_auth;
  end if;

  select count(*) into v_service
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname = any (v_names)
     and has_function_privilege('service_role', p.oid, 'execute');

  if v_service < array_length(v_names, 1) then
    raise exception '202612241700: service_role فقد صلاحية على % دالة',
      array_length(v_names, 1) - v_service;
  end if;
end $$;

commit;
