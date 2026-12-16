-- ============================================================================
-- 202612160011_security_trigger_functions.sql
--
-- مجموعة «الأجهزة والجلسات» — كل دوال التريجر الأمنية اللي على الإنتاج ومش في
-- الريبو. منقولة بايت ببايت من تفريغ pg_get_functiondef الحي (16 ديسمبر 2026).
--
-- اللي في الملف (5):
--   * trg_revoke_devices_on_password_change — تغيير `auth.users.encrypted_password`
--     بيلغي كل الأجهزة الموثوقة وكل ارتفاع جلسة للمستخدم.
--   * trg_revoke_devices_on_mfa_removed — إزالة آخر عامل MFA موثّق بتعمل نفس الإلغاء.
--   * trg_enforce_company_member_limit — عند إضافة عضو: لو الشركة وصلت
--     `companies.max_users` الطلب بيترفض بـ23514.
--   * trg_log_successful_login — بتسجّل الدخول الناجح.
--   * trg_cash_transactions_fill_treasury — بتكمّل `treasury_id` على حركة الكاش.
--
-- ⚠ **الدوال لوحدها مش بتحمي حاجة.** اللي بينفّذ هو التريجر، والتريجرات دي على
-- `auth.users` و`auth.mfa_factors` (سكيما Supabase، مش في baseline الإنتاج) وعلى
-- `public.company_members` و`public.cash_transactions`. تعريفاتهم لسه مش عندي —
-- TODO في آخر الملف بالاستعلام اللي بيجيبهم، والملف بيتشغّل لما يوصلوا.
--
-- ⚠ اعتمادية لازم تتأكد قبل التشغيل: `trg_enforce_company_member_limit` بتقرا
-- `companies.max_users`. الريبو بيضيف 6 أعمدة اشتراك في 202610200001 بس **مش
-- max_users** — فلو العمود مش موجود، الدالة بترجع خطأ عند أي إضافة عضو.
--
-- الصلاحيات: مسحوبة من public و anon، وممنوحة لـauthenticated و service_role
-- (التريجر بيشتغل بصلاحية المالك، فمش محتاج grant أصلاً — ده للاتساق مع 075).
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;

-- trg_revoke_devices_on_password_change()
CREATE OR REPLACE FUNCTION public.trg_revoke_devices_on_password_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  begin
    if new.encrypted_password is distinct from old.encrypted_password then
      update public.admin_trusted_devices
         set revoked_at = now(), revoked_reason = 'password_changed'
       where user_id = new.id and revoked_at is null;
      delete from public.admin_session_elevations where user_id = new.id;
    end if;
  exception when others then
    null;   -- لا نُفشل عملية المصادقة أبدًا بسبب هذا الإجراء
  end;
  return new;
end;
$function$;
revoke all on function public.trg_revoke_devices_on_password_change() from public, anon;
grant execute on function public.trg_revoke_devices_on_password_change() to authenticated, service_role;

-- trg_revoke_devices_on_mfa_removed()
CREATE OR REPLACE FUNCTION public.trg_revoke_devices_on_mfa_removed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  begin
    -- لو ما بقاش للحساب أي عامل موثّق، كل الأجهزة الموثوقة تُلغى
    if not exists (
      select 1 from auth.mfa_factors f
       where f.user_id = old.user_id and f.status = 'verified'
    ) then
      update public.admin_trusted_devices
         set revoked_at = now(), revoked_reason = 'mfa_disabled'
       where user_id = old.user_id and revoked_at is null;
      delete from public.admin_session_elevations where user_id = old.user_id;
    end if;
  exception when others then
    null;
  end;
  return old;
end;
$function$;
revoke all on function public.trg_revoke_devices_on_mfa_removed() from public, anon;
grant execute on function public.trg_revoke_devices_on_mfa_removed() to authenticated, service_role;

-- trg_enforce_company_member_limit()
CREATE OR REPLACE FUNCTION public.trg_enforce_company_member_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_max  int;
  v_used int;
begin
  select c.max_users into v_max from public.companies c where c.id = new.company_id;
  if v_max is null then
    return new;
  end if;

  select count(*) into v_used
    from public.company_members m
   where m.company_id = new.company_id and m.is_active;

  if v_used >= v_max then
    raise exception 'company_user_limit_reached: الشركة وصلت حد المستخدمين (%)', v_max
      using errcode = '23514';
  end if;

  return new;
end;
$function$;
revoke all on function public.trg_enforce_company_member_limit() from public, anon;
grant execute on function public.trg_enforce_company_member_limit() to authenticated, service_role;

-- trg_log_successful_login()
CREATE OR REPLACE FUNCTION public.trg_log_successful_login()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.last_sign_in_at is not null
     and (old.last_sign_in_at is null or new.last_sign_in_at > old.last_sign_in_at) then
    insert into public.login_events (user_id, email, success, reason, ip, user_agent)
    values (new.id, new.email, true, 'sign_in',
            nullif(current_setting('request.headers', true)::json->>'x-forwarded-for', '')::inet,
            nullif(current_setting('request.headers', true)::json->>'user-agent', ''));
  end if;
  return new;
end;
$function$;
revoke all on function public.trg_log_successful_login() from public, anon;
grant execute on function public.trg_log_successful_login() to authenticated, service_role;

-- trg_cash_transactions_fill_treasury()
CREATE OR REPLACE FUNCTION public.trg_cash_transactions_fill_treasury()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_treasury public.treasuries%rowtype;
begin
  if new.treasury_id is null then
    -- 1) خزنة الحساب نفسه. cash_account_id فريد، فهي بتاعة الحساب بالظبط.
    if new.account_id is not null then
      select * into v_treasury
        from public.treasuries t
       where t.company_id = new.company_id
         and t.cash_account_id = new.account_id
       order by t.is_active desc, t.created_at
       limit 1;
    end if;

    -- 2) خزنة main بتاعة فرع الحركة.
    if v_treasury.id is null and new.branch_id is not null then
      select * into v_treasury
        from public.treasuries t
       where t.company_id = new.company_id
         and t.branch_id = new.branch_id
         and t.kind = 'main'
       order by t.is_active desc, t.created_at
       limit 1;
    end if;

    -- 3) خزنة main بتاعة الشركة.
    if v_treasury.id is null then
      select * into v_treasury
        from public.treasuries t
       where t.company_id = new.company_id
         and t.kind = 'main'
       order by t.is_active desc, t.created_at
       limit 1;
    end if;

    -- مفيش خزنة خالص: نسيبها NULL، الإدراج بيكمل عادي.
    new.treasury_id := v_treasury.id;
  end if;

  -- الفرع من الخزنة اللي اتحددت، سواء كانت موجودة أصلًا أو اتختارت هنا.
  if new.branch_id is null and new.treasury_id is not null then
    select t.branch_id into new.branch_id
      from public.treasuries t
     where t.id = new.treasury_id;
  end if;

  return new;
end;
$function$;
revoke all on function public.trg_cash_transactions_fill_treasury() from public, anon;
grant execute on function public.trg_cash_transactions_fill_treasury() to authenticated, service_role;

do $$
declare
  v_missing text;
begin
  select string_agg(f, ', ') into v_missing from unnest(array['trg_cash_transactions_fill_treasury','trg_enforce_company_member_limit','trg_log_successful_login','trg_revoke_devices_on_mfa_removed','trg_revoke_devices_on_password_change']) f
   where not exists (select 1 from pg_proc p
                        join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = f);
  if v_missing is not null then
    raise exception 'functions missing after migration: %', v_missing;
  end if;
  raise notice '5 function(s) in place';
end $$;

commit;
