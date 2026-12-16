-- ============================================================================
-- 202612160004_drop_broken_tenant_helpers.sql
--
-- يشيل دالتين معطوبتين من الإنتاج:
--   public.get_my_tenant()
--   public.get_my_tenant_id()
--
-- السبب: الاتنين بيقروا `profiles.tenant_id` و`profiles.deleted_at`، والعمودين
-- **مش موجودين** في `public.profiles` على الإنتاج (baseline 12 ديسمبر). يعني أي
-- نداء ليهم بيرجع `column does not exist` — مش بيرجّع صلاحية غلط، بيرجع خطأ.
--
-- ليه بنشيلهم مش بنصلّحهم: مفيش مصدر للحقيقة للـtenant في الموديل الحالي.
-- الشركة (`company_id`) هي وحدة العزل، و`tenants` عيلة قديمة. تصليح الدالتين
-- معناه اختراع ربط بين المستخدم والـtenant، وده قرار موديل مش تصليح.
--
-- اللي بيتأثر (اتأكدنا منه على الريبو): صفر ذكر في التطبيق (`lib/`, `test/`).
-- اللي بينادوهم موجود على الإنتاج بس ومش في سلسلة migrations، وكله معطوب
-- أصلاً اليوم: add_payment_atomic، create_invoice_atomic، void_invoice_atomic،
-- next_invoice_number، next_sequence، apply_stock_delta، وسياسات على invoices
-- و invoice_counters و reps.
--
-- الترتيب مهم: السياسات اللي بتعتمد عليهم لازم تتشال الأول، وإلا الـdrop بيفشل
-- بـ"cannot drop function because other objects depend on it". البلوك الأول
-- بيدور على أي سياسة في public بتشير للدالتين ويشيلها، وبيقوله شال إيه بالظبط.
--
-- ملاحظة: الدوال اللي بتناديهم من جوه جسمها (زي add_payment_atomic) Postgres
-- مابيسجّلش اعتماد عليها، فالـdrop بينجح ويسيبهم — وهما معطوبين أصلاً.
--
-- التشغيل: محمد / الـDB agent. الملف ده **بيغيّر** القاعدة (drop)، مش مرجعي.
-- ============================================================================

begin;

do $$
declare
  r record;
  v_dropped int := 0;
begin
  for r in
    select schemaname, tablename, policyname,
           coalesce(qual, '') || ' ' || coalesce(with_check, '') as expr
      from pg_policies
     where schemaname = 'public'
       and (coalesce(qual, '') || ' ' || coalesce(with_check, '')) ~ 'get_my_tenant'
  loop
    execute format('drop policy if exists %I on %I.%I', r.policyname, r.schemaname, r.tablename);
    raise notice 'dropped policy %.% (referenced get_my_tenant)', r.tablename, r.policyname;
    v_dropped := v_dropped + 1;
  end loop;
  raise notice 'policies dropped: %', v_dropped;
end $$;

-- لو أي view لسه بيشير ليهم، الـdrop هيفشل ويقول اسمه — ساعتها يتشال في ملف لوحده.
drop function if exists public.get_my_tenant();
drop function if exists public.get_my_tenant_id();

-- ---------------------------------------------------------------------------
-- تحقق داخل نفس المعاملة
-- ---------------------------------------------------------------------------
do $$
declare
  v_left text;
begin
  select string_agg(p.oid::regprocedure::text, ', ') into v_left
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('get_my_tenant', 'get_my_tenant_id');

  if v_left is not null then
    raise exception 'still present: %', v_left;
  end if;

  if exists (
    select 1 from pg_policies
     where schemaname = 'public'
       and (coalesce(qual, '') || ' ' || coalesce(with_check, '')) ~ 'get_my_tenant'
  ) then
    raise exception 'a policy still references get_my_tenant';
  end if;

  raise notice 'tenant helpers removed';
end $$;

commit;

-- ============================================================================
-- ROLLBACK — إعادة إنشاء الدالتين زي ما كانوا على الإنتاج (بأجسامهم المعطوبة).
-- شغّله بس لو اكتشفت إن فيه حاجة محتاجاهم.
-- ============================================================================
-- create or replace function public.get_my_tenant()
--  returns uuid language sql stable security definer set search_path to ''
-- as $function$
--   SELECT tenant_id FROM public.profiles WHERE id = auth.uid();
-- $function$;
--
-- create or replace function public.get_my_tenant_id()
--  returns uuid language sql stable security definer set search_path to 'public'
-- as $function$
--     SELECT COALESCE(
--         NULLIF(current_setting('request.jwt.claims', true)::jsonb
--                -> 'app_metadata' ->> 'tenant_id', '')::uuid,
--         (SELECT tenant_id FROM profiles
--           WHERE id = auth.uid() AND deleted_at IS NULL LIMIT 1)
--     );
-- $function$;
--
-- grant execute on function public.get_my_tenant() to authenticated, service_role, anon;
-- grant execute on function public.get_my_tenant_id() to authenticated, service_role, anon;
