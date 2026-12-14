-- ============================================================================
-- Migration : 202612140104_gl_accounting_write_permissions.sql
-- Purpose   : بند (2) من مراجعة الأمن على ميجريشنات المحاسبة — دوال الكتابة في
--             اليومية كانت ممنوحة لـauthenticated بفحص عضوية بس، يعني أي
--             كاشير يقدر يترحّل قيد يدوي أو يعكس قيد أو يعدّل دليل الحسابات
--             من الـAPI. هنا الفحص بقى عضوية **و** الصلاحية، على نفس نمط 078.
--
-- الأكواد المستخدمة (موجودة في كتالوج الصلاحيات في التطبيق):
--   * accounting.manage — «إضافة قيود وتعديل دليل الحسابات»:
--       gl_post_manual_entry، gl_reverse_entry، gl_create_account،
--       gl_update_account
--   * settings.company — «إعدادات الشركة»:
--       gl_set_fiscal_year. الدالة مش بتسجل قيد ولا بتعدل حساب، هي بتكتب
--       fiscal_year_start_month في company_settings، وتغييرها بيعيد تسمية
--       فترة كل التقارير مرة واحدة — يعني إعداد شركة مش عملية محاسبة.
--
-- وكمان بيتسحب الـgrant من دالتين مالهمش أي نداء من التطبيق:
--   * gl_post_entry — كل الـposting بينادي _gl_post_entry_core الداخلية.
--   * gl_seed_default_chart — تسجيل الشركة بينادي _gl_seed_chart_core مباشرة
--     من التريجر على companies.
--
-- النموذج deny-list: الكودين مسموحين افتراضيًا لكل الأعضاء، فاللي بيتأثر هو
-- عضو صاحب الشركة منعه صراحةً — وده المقصود.
--
-- منطق القيود نفسه ما اتلمسش: الأجسام منقولة زي ما هي من 071/072، التغيير
-- في بلوك الصلاحية بس. آمن يتنفذ أكثر من مرة.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) gl_post_manual_entry — قيد يدوي
-- ---------------------------------------------------------------------------

create or replace function public.gl_post_manual_entry(
  p_company_id uuid,
  p_entry_date timestamptz,
  p_memo text,
  p_lines jsonb,
  p_client_uuid uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;
  if p_client_uuid is null then
    raise exception 'A manual entry needs a client uuid' using errcode = '22023';
  end if;
  return public._gl_post_entry_core(
    p_company_id, p_entry_date, 'manual', p_client_uuid, p_lines, p_memo, null
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 2) gl_reverse_entry — عكس قيد
-- ---------------------------------------------------------------------------

-- التوقيع بياخد رقم القيد بس، فالشركة بتتقرا من صف القيد. الفحص بيتعمل قبل
-- أي كتابة، وقبل حتى الرجوع المبكر لو القيد معكوس خلاص.
create or replace function public.gl_reverse_entry(p_entry_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_entry  public.gl_journal_entries%rowtype;
  v_lines  jsonb;
  v_new_id uuid;
begin
  select * into v_entry from public.gl_journal_entries where id = p_entry_id;
  if v_entry.id is null then
    raise exception 'Journal entry % does not exist', p_entry_id using errcode = '23503';
  end if;
  if not (public.is_company_member(v_entry.company_id)
          and public.has_permission(v_entry.company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage',
      v_entry.company_id using errcode = '42501';
  end if;
  if v_entry.reversal_of is not null then
    raise exception 'Entry % is itself a reversal', p_entry_id using errcode = '23514';
  end if;
  if v_entry.reversed_by is not null then
    return v_entry.reversed_by;
  end if;

  select jsonb_agg(jsonb_build_object(
           'account', a.code,
           'debit', l.credit,
           'credit', l.debit,
           'memo', l.memo,
           'party_type', l.party_type,
           'party_id', l.party_id
         ) order by l.line_no)
    into v_lines
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
   where l.entry_id = p_entry_id;

  v_new_id := public._gl_post_entry_core(
    v_entry.company_id,
    now(),
    v_entry.source_type,
    v_entry.source_id,
    v_lines,
    coalesce('عكس قيد: ' || coalesce(v_entry.memo, v_entry.entry_no::text), 'عكس قيد'),
    p_entry_id
  );

  update public.gl_journal_entries
     set status = 'reversed', reversed_by = v_new_id
   where id = p_entry_id;

  return v_new_id;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 3) gl_create_account — إضافة حساب
-- ---------------------------------------------------------------------------

create or replace function public.gl_create_account(
  p_company_id uuid,
  p_code text,
  p_name text,
  p_kind text,
  p_normal_side text,
  p_parent_code text default null,
  p_is_postable boolean default true
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_parent uuid;
  v_id     uuid;
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;
  if p_kind not in ('asset', 'liability', 'equity', 'revenue', 'expense') then
    raise exception 'Unknown account kind %', p_kind using errcode = '22023';
  end if;
  if p_normal_side not in ('debit', 'credit') then
    raise exception 'Unknown normal side %', p_normal_side using errcode = '22023';
  end if;
  if btrim(coalesce(p_code, '')) = '' or btrim(coalesce(p_name, '')) = '' then
    raise exception 'An account needs a code and a name' using errcode = '22023';
  end if;

  if p_parent_code is not null then
    select id into v_parent from public.gl_accounts
     where company_id = p_company_id and code = p_parent_code;
    if v_parent is null then
      raise exception 'Parent account % does not exist', p_parent_code
        using errcode = '23503';
    end if;
  end if;

  insert into public.gl_accounts
    (company_id, code, name, kind, normal_side, parent_id, is_postable)
  values
    (p_company_id, btrim(p_code), btrim(p_name), p_kind, p_normal_side,
     v_parent, p_is_postable)
  returning id into v_id;

  return v_id;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 4) gl_update_account — تعديل حساب
-- ---------------------------------------------------------------------------

-- The code is the account's identity in every posting rule, so it cannot be
-- changed here: rename it, move it under another grouping account, or stop
-- using it. A code is only ever set once, at creation.
create or replace function public.gl_update_account(
  p_account_id uuid,
  p_name text,
  p_is_active boolean,
  p_parent_code text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_account public.gl_accounts%rowtype;
  v_parent  uuid;
begin
  select * into v_account from public.gl_accounts where id = p_account_id;
  if v_account.id is null then
    raise exception 'Account % does not exist', p_account_id using errcode = '23503';
  end if;
  if not (public.is_company_member(v_account.company_id)
          and public.has_permission(v_account.company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage',
      v_account.company_id using errcode = '42501';
  end if;

  if p_parent_code is not null then
    select id into v_parent from public.gl_accounts
     where company_id = v_account.company_id and code = p_parent_code;
    if v_parent is null then
      raise exception 'Parent account % does not exist', p_parent_code
        using errcode = '23503';
    end if;
    if v_parent = p_account_id then
      raise exception 'An account cannot be its own parent' using errcode = '23514';
    end if;
  end if;

  update public.gl_accounts
     set name = coalesce(nullif(btrim(p_name), ''), name),
         is_active = coalesce(p_is_active, is_active),
         parent_id = case when p_parent_code is null then parent_id else v_parent end,
         updated_at = now()
   where id = p_account_id;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 5) gl_set_fiscal_year — إعداد شركة، مش عملية محاسبة
-- ---------------------------------------------------------------------------

create or replace function public.gl_set_fiscal_year(
  p_company_id uuid,
  p_month int
)
returns void
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'settings.company')) then
    raise exception 'Permission denied: % needs membership and settings.company', p_company_id
      using errcode = '42501';
  end if;
  if p_month is null or p_month < 1 or p_month > 12 then
    raise exception 'The fiscal year starts in a month between 1 and 12'
      using errcode = '22023';
  end if;
  insert into public.company_settings (company_id, fiscal_year_start_month)
  values (p_company_id, p_month)
  on conflict (company_id)
  do update set fiscal_year_start_month = excluded.fiscal_year_start_month;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 6) إعادة المنح بعد كل create or replace (تريجر 075)
-- ---------------------------------------------------------------------------

revoke all on function public.gl_post_manual_entry(uuid, timestamptz, text, jsonb, uuid)
  from public, anon;
grant execute on function public.gl_post_manual_entry(uuid, timestamptz, text, jsonb, uuid)
  to authenticated;

revoke all on function public.gl_reverse_entry(uuid) from public, anon;
grant execute on function public.gl_reverse_entry(uuid) to authenticated;

revoke all on function public.gl_create_account(uuid, text, text, text, text, text, boolean)
  from public, anon;
grant execute on function public.gl_create_account(uuid, text, text, text, text, text, boolean)
  to authenticated;

revoke all on function public.gl_update_account(uuid, text, boolean, text) from public, anon;
grant execute on function public.gl_update_account(uuid, text, boolean, text) to authenticated;

revoke all on function public.gl_set_fiscal_year(uuid, int) from public, anon;
grant execute on function public.gl_set_fiscal_year(uuid, int) to authenticated;

-- ---------------------------------------------------------------------------
-- 7) الدوال اللي مالها أي نداء: سحب المنح، والدوال نفسها بتفضل موجودة
--    (SQL Editor / service role لسه يقدر يستخدمها لو احتاج).
-- ---------------------------------------------------------------------------

revoke all on function public.gl_post_entry(uuid, timestamptz, text, uuid, jsonb, text)
  from public, anon, authenticated;
revoke all on function public.gl_seed_default_chart(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 8) تحقق: الفحص بيقرا تعريف الدوال نفسها، مش أسماءها بس
-- ---------------------------------------------------------------------------

do $$
declare
  v_def  text;
  v_n    int;
  v_name text;
begin
  foreach v_name in array array[
    'gl_post_manual_entry', 'gl_reverse_entry', 'gl_create_account',
    'gl_update_account', 'gl_set_fiscal_year'
  ] loop
    select count(*) into v_n
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = v_name;
    if v_n <> 1 then
      raise exception 'expected exactly one %, found %', v_name, v_n;
    end if;

    select pg_get_functiondef(p.oid) into v_def
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = v_name;
    if position('has_permission' in v_def) = 0 then
      raise exception '% does not check has_permission', v_name;
    end if;

    if not has_function_privilege('authenticated',
           (select p.oid from pg_proc p
              join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.proname = v_name
             limit 1), 'EXECUTE') then
      raise exception 'authenticated lost EXECUTE on %', v_name;
    end if;
  end loop;

  -- gl_set_fiscal_year لازم يكون على settings.company مش accounting.manage.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'gl_set_fiscal_year';
  if position('settings.company' in v_def) = 0 then
    raise exception 'gl_set_fiscal_year does not check settings.company';
  end if;

  -- والاتنين المسحوبين مايكونش ليهم EXECUTE لـauthenticated.
  foreach v_name in array array['gl_post_entry', 'gl_seed_default_chart'] loop
    if has_function_privilege('authenticated',
         (select p.oid from pg_proc p
            join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname = v_name
           limit 1), 'EXECUTE') then
      raise exception 'authenticated still has EXECUTE on %', v_name;
    end if;
  end loop;

  raise notice 'accounting write permissions ready';
end $$;

notify pgrst, 'reload schema';

commit;
