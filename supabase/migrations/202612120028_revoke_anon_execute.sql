-- 202612120028_revoke_anon_execute.sql
--
-- مراجعة الأمان: `pg_default_acl` في Supabase بيدي `anon` و`authenticated`
-- صلاحية EXECUTE تلقائيًا على أي دالة جديدة في `public`. النتيجة إن 159 دالة
-- كانت قابلة للتنفيذ بالـanon key، اللي منشور في الـAPK — وأخطرها
-- `promote_platform_admin` اللي بيسمح لأي حد يرقّي نفسه platform admin
-- ويشوف بيانات كل الشركات.
--
-- على production الـACL اتظبط يدويًا، لكن الريبو مفيهوش أي REVOKE، فأي نشر
-- من الصفر بيرجّع الثغرة. الملف ده بيثبت القاعدة في الريبو.
--
-- مفيش أي تغيير في منطق أي دالة — صلاحيات بس.

begin;

-- 1) الدالة الحرجة: مفيش حد ينفّذها من بره.
revoke all on function public.promote_platform_admin(text) from public, anon, authenticated;

-- 2) منع تكرار النمط للدوال الجديدة: anon مش هياخد EXECUTE تلقائي.
--    (authenticated بيفضل زي ما هو — التطبيق بينادي الـRPCs كـauthenticated.)
alter default privileges in schema public revoke execute on functions from anon;

-- 3) الدوال اللي anon عنده عليها EXECUTE وهي بتعمل شغل حساس. الحماية الداخلية
--    موجودة في معظمها، بس الـgrant أوسع من اللازم.
do $$
declare
  v_fn text;
  v_names text[] := array[
    'create_invoice_atomic',
    'add_payment_atomic',
    'apply_stock_delta',
    'custody_transfer_cash',
    'create_employee_user',
    '_seed_main_treasury',
    'get_rep_collections',
    'get_customer_unpaid_invoices',
    'company_backup_export'
  ];
begin
  for v_fn in
    select p.oid::regprocedure::text
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname = any (v_names)
  loop
    execute format('revoke all on function %s from public, anon', v_fn);
  end loop;
end $$;

commit;
