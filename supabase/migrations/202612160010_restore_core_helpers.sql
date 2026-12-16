-- ============================================================================
-- 202612160010_restore_core_helpers.sql
--
-- الدوال الأساسية اللي من غيرها install من الصفر مايطلعش نسخة شغالة.
-- موجودة على الإنتاج، ومش موجودة في `supabase/migrations`.
--
-- المصدر: تفريغ حي من `pg_get_functiondef` لكل دوال `public`
-- (public_functions_live_2026-12-16) — التعريفات منقولة **بايت ببايت** من اللايف،
-- مش من baseline 12 ديسمبر.
--
-- اللي في الملف:
--   * request_header(text)      — قراءة هيدر الطلب من `request.headers`
--   * log_audit_event(...)      — كاتب سجل التدقيق (اتنين overload)
--   * seed_cash_for_company     — بذر الخزنة/الحساب النقدي لشركة جديدة
--   * _custody_main_warehouse   — المخزن الرئيسي للعهدة
--   * _seed_main_treasury       — الخزنة الافتراضية
--   * trg_companies_seed_cash   — التريجر اللي بينادي البذر عند إنشاء شركة
--
-- التريجر `trg_companies_seed_cash` مضاف معاهم لأنه بدون `seed_cash_for_company`
-- مجرد دالة مش بتتنادى من حد: الشركة الجديدة مش بتاخد خزنة، وده اللي بيكسر أول
-- فاتورة على أي نسخة جديدة.
--
-- الصلاحيات: كلهم `authenticated` و`service_role`، وسحب `public` و`anon` —
-- نفس قاعدة 075 (مفيش دالة جديدة تتفتح لـanon غير اللي في الـwhitelist).
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;

-- _custody_main_warehouse(uuid)
CREATE OR REPLACE FUNCTION public._custody_main_warehouse(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_id uuid;
begin
  select id into v_id from warehouses where company_id = p_company_id and kind='main' limit 1;
  if v_id is null then raise exception 'No main warehouse for company %', p_company_id; end if;
  return v_id;
end $function$;
revoke all on function public._custody_main_warehouse(uuid) from public, anon;
grant execute on function public._custody_main_warehouse(uuid) to authenticated, service_role;

-- _seed_main_treasury(uuid, numeric, text)
CREATE OR REPLACE FUNCTION public._seed_main_treasury(p_company_id uuid, p_amount numeric, p_notes text DEFAULT 'رصيد افتتاحي'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_main uuid;
  v_account uuid;
  v_ref uuid := gen_random_uuid();
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;

  v_main := public._custody_main_treasury(p_company_id);

  -- حساب الخزنة الرئيسية نفسها، مش «أول حساب نشط في الشركة»: الأول كان
  -- ممكن يقع على حساب عهدة مندوب لو اتخلق قبلها.
  select t.cash_account_id into v_account
    from public.treasuries t where t.id = v_main;
  if v_account is null then
    raise exception 'Main treasury % has no cash account', v_main;
  end if;

  -- The opening balance of the main treasury is seeded once in the life of a
  -- company, before any shift exists to hold it. The guard is stood down for
  -- this transaction only (is_local = true), which is the accountant's rule:
  -- the opening balance is allowed without a shift, everything after it is not.
  perform set_config('hesaby.cash_shift_guard', 'off', true);

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account, v_main, 'in', p_amount,
     'opening', v_ref::text, p_notes, auth.uid(), now());

  return jsonb_build_object('reference', v_ref, 'amount', p_amount,
                             'treasury_id', v_main);
end $function$;
revoke all on function public._seed_main_treasury(uuid, numeric, text) from public, anon;
grant execute on function public._seed_main_treasury(uuid, numeric, text) to authenticated, service_role;

-- log_audit_event(text, text, uuid, jsonb)
CREATE OR REPLACE FUNCTION public.log_audit_event(p_action text, p_target_type text, p_target_id uuid, p_details jsonb DEFAULT '{}'::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_actor_id uuid := auth.uid();
    v_actor_email text;
BEGIN
    SELECT email INTO v_actor_email FROM auth.users WHERE id = v_actor_id;
    
    INSERT INTO public.audit_logs (actor_id, actor_email, action, target_type, target_id, details)
    VALUES (v_actor_id, v_actor_email, p_action, p_target_type, p_target_id, p_details);
END;
$function$;
revoke all on function public.log_audit_event(text, text, uuid, jsonb) from public, anon;
grant execute on function public.log_audit_event(text, text, uuid, jsonb) to authenticated, service_role;

-- log_audit_event(text, text, uuid, text, text, jsonb, jsonb)
CREATE OR REPLACE FUNCTION public.log_audit_event(p_action text, p_entity_type text, p_entity_id uuid, p_entity_label text DEFAULT NULL::text, p_reason text DEFAULT NULL::text, p_before jsonb DEFAULT NULL::jsonb, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_actor_id uuid := auth.uid();
    v_actor_email text;
BEGIN
    SELECT email INTO v_actor_email FROM auth.users WHERE id = v_actor_id;
    
    INSERT INTO public.audit_logs (
        actor_user_id, actor_email, action, entity_type, entity_id, entity_label, reason, before_state, after_state
    )
    VALUES (
        v_actor_id, v_actor_email, p_action, p_entity_type, p_entity_id, p_entity_label, p_reason, p_before, p_after
    );
END;
$function$;
revoke all on function public.log_audit_event(text, text, uuid, text, text, jsonb, jsonb) from public, anon;
grant execute on function public.log_audit_event(text, text, uuid, text, text, jsonb, jsonb) to authenticated, service_role;

-- request_header(text)
CREATE OR REPLACE FUNCTION public.request_header(p_name text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
AS $function$
declare
  v_headers json;
begin
  begin
    v_headers := current_setting('request.headers', true)::json;
  exception when others then
    return null;
  end;
  if v_headers is null then
    return null;
  end if;
  return nullif(v_headers->>p_name, '');
end;
$function$;
revoke all on function public.request_header(text) from public, anon;
grant execute on function public.request_header(text) to authenticated, service_role;

-- seed_cash_for_company(uuid)
CREATE OR REPLACE FUNCTION public.seed_cash_for_company(p_company_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.cash_accounts (company_id, name, type)
  values (p_company_id, 'الخزنة النقدية', 'cash')
  on conflict (company_id, name) do nothing;

  insert into public.cash_accounts (company_id, name, type)
  values (p_company_id, 'حساب البطاقة', 'card')
  on conflict (company_id, name) do nothing;

  insert into public.cash_categories (company_id, name, kind, is_system)
  values
    (p_company_id, 'بيع نقدي',           'income',  true),
    (p_company_id, 'بيع بطاقة',          'income',  true),
    (p_company_id, 'دفعة عميل',          'income',  true),
    (p_company_id, 'إيرادات أخرى',       'income',  true),
    (p_company_id, 'مشتريات',            'expense', true),
    (p_company_id, 'دفعة مورد',          'expense', true),
    (p_company_id, 'إيجار',              'expense', true),
    (p_company_id, 'كهرباء ومياه',       'expense', true),
    (p_company_id, 'إنترنت واتصالات',    'expense', true),
    (p_company_id, 'رواتب',              'expense', true),
    (p_company_id, 'سلف موظفين',         'expense', true),
    (p_company_id, 'صيانة',              'expense', true),
    (p_company_id, 'نقل وشحن',           'expense', true),
    (p_company_id, 'مصاريف أخرى',        'expense', true),
    (p_company_id, 'تحويل بين الحسابات', 'transfer', true)
  on conflict (company_id, name) do nothing;
end;
$function$;
revoke all on function public.seed_cash_for_company(uuid) from public, anon;
grant execute on function public.seed_cash_for_company(uuid) to authenticated, service_role;

-- trg_companies_seed_cash()
CREATE OR REPLACE FUNCTION public.trg_companies_seed_cash()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.seed_cash_for_company(new.id);
  return new;
end;
$function$;
revoke all on function public.trg_companies_seed_cash() from public, anon;
grant execute on function public.trg_companies_seed_cash() to authenticated, service_role;

-- تريجر بذر الخزنة على الشركات الجديدة
drop trigger if exists trg_companies_seed_cash on public.companies;
create trigger trg_companies_seed_cash
after insert on public.companies
for each row execute function public.trg_companies_seed_cash();

do $$
declare
  v_missing text;
begin
  select string_agg(f, ', ') into v_missing from unnest(array['request_header','log_audit_event','seed_cash_for_company','_custody_main_warehouse','_seed_main_treasury','trg_companies_seed_cash']) f
   where not exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
                        where n.nspname='public' and p.proname=f);
  if v_missing is not null then
    raise exception 'functions missing after migration: %', v_missing;
  end if;

  if not exists (select 1 from pg_trigger where tgname='trg_companies_seed_cash') then
    raise exception 'trg_companies_seed_cash trigger is missing';
  end if;

  raise notice 'core helpers in place';
end $$;

commit;
