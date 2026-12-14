-- ============================================================================
-- Migration : 202612140102_gl_backfill_all_documents.sql
-- Purpose   : One backfill entry point per company, covering every document
--             type, so a company can be brought into the journal with a single
--             call and nothing else has to be remembered.
--
-- Nothing here runs by itself. This is the function someone calls, per
-- company, when they decide that company's history should be posted.
--
-- What it posts
--   sales, sale returns, purchases, purchase returns, expenses, customer
--   payments, supplier payments, salaries (the month's accrual and, when the
--   salary was already paid, its settlement).
--
-- What it never does
--   * It never posts a document twice: every writer is idempotent on the
--     document, so a second run posts nothing new.
--   * It never touches a salary that the old rule already expensed and paid:
--     that salary's entry is reused and its settlement is skipped.
--   * It never deletes or edits an existing entry.
--
-- العائد (posted / created / existing)
--   الـwriters بترجّع رقم القيد الموجود كمان لما يكون الوثيقة متسجلة قبل كده،
--   فـ`posted` لوحده كان بيخلط الجديد بالموجود (مرتب اتسجل قبل كده كان
--   بيتحسب «posted» تاني). هنا بناخد snapshot لأعداد القيود لكل source_type
--   قبل وبعد، والفرق هو `created` (الجديد فعلًا)، و`posted - created` هو
--   `existing`. مش بنلمس `_gl_post_entry_core` ولا أي writer.
--
-- Safe to run more than once.
-- ============================================================================

begin;

-- المخرجات اتوسّعت، و`create or replace` مش بيغيّر نوع الإرجاع: الدروب قبل
-- الإنشاء. الدوال اللي بتناديها (gl_backfill_company / gl_backfill_all)
-- بتتعاد تعريفها في نفس الملف تحت.
drop function if exists public.gl_backfill_company_documents(uuid, timestamptz);
drop function if exists public.gl_backfill_all_documents(timestamptz);

create or replace function public.gl_backfill_company_documents(
  p_company_id uuid,
  p_from timestamptz default null
)
returns table (
  document text,
  posted int,
  created int,
  existing int,
  failed int
)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_row     record;
  v_rec     record;
  v_type    text;
  v_types   text[];
  v_out     jsonb := '[]'::jsonb;
  v_before  jsonb := '{}'::jsonb;
  v_after   jsonb := '{}'::jsonb;
  v_created int;
begin
  -- استثناء `auth.uid() is null` ده للـSQL Editor وservice_role بس: التنفيذ
  -- اليدوي من غير مستخدم مسجّل لازم يقدر يعمل backfill. و`anon` ممنوع ياخد
  -- EXECUTE على الدالة دي — الطلب المجهول بيبقى uid بتاعه null، فلو الـanon
  -- عنده EXECUTE هيعدي من الاستثناء ده ويترحّل قيود من غير أي هوية.
  -- (المنح تحت: authenticated بس، والـrevoke من anon في نفس البلوك.)
  if not (auth.uid() is null
          or (public.is_company_member(p_company_id)
              and public.has_permission(p_company_id, 'accounting.manage'))) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;
  if not public.gl_ready(p_company_id) then
    raise exception 'Company % has no chart of accounts', p_company_id
      using errcode = '22023';
  end if;

  -- snapshot قبل: عدد القيود القائمة لكل source_type.
  select coalesce(jsonb_object_agg(t.source_type, t.n), '{}'::jsonb)
    into v_before
    from (
      select e.source_type, count(*)::int as n
        from public.gl_journal_entries e
       where e.company_id = p_company_id
         and e.reversal_of is null
       group by e.source_type
    ) t;

  for v_row in
    select * from public._gl_backfill_company_core(p_company_id, p_from)
  loop
    v_types := case v_row.document
                 when 'sales' then array['sale']
                 when 'sale_returns' then array['sale_return']
                 when 'purchases' then array['purchase']
                 when 'expenses' then array['expense']
                 when 'customer_payments' then array['customer_payment']
                 when 'supplier_payments' then array['supplier_payment']
                 else array[]::text[]
               end;
    v_out := v_out || jsonb_build_object(
      'document', v_row.document,
      'posted', v_row.posted,
      'failed', v_row.failed,
      'types', to_jsonb(v_types)
    );
  end loop;

  for v_row in
    select * from public.gl_backfill_purchase_returns(p_company_id, p_from)
  loop
    v_out := v_out || jsonb_build_object(
      'document', 'purchase_returns',
      'posted', v_row.posted,
      'failed', v_row.failed,
      'types', to_jsonb(array['purchase_return']::text[])
    );
  end loop;

  for v_row in
    select * from public._gl_backfill_payroll(p_company_id, p_from)
  loop
    v_out := v_out || jsonb_build_object(
      'document', 'payroll_accrual',
      'posted', v_row.posted,
      'failed', v_row.failed,
      'types', to_jsonb(array['payroll', 'payroll_payment']::text[])
    );
  end loop;

  -- snapshot بعد، والفرق لكل document هو الجديد فعلًا.
  select coalesce(jsonb_object_agg(t.source_type, t.n), '{}'::jsonb)
    into v_after
    from (
      select e.source_type, count(*)::int as n
        from public.gl_journal_entries e
       where e.company_id = p_company_id
         and e.reversal_of is null
       group by e.source_type
    ) t;

  for v_rec in select value from jsonb_array_elements(v_out)
  loop
    document := v_rec->>'document';
    posted := coalesce((v_rec->>'posted')::int, 0);
    failed := coalesce((v_rec->>'failed')::int, 0);

    v_created := 0;
    for v_type in select jsonb_array_elements_text(v_rec->'types')
    loop
      v_created := v_created + greatest(
        0,
        coalesce((v_after->>v_type)::int, 0) - coalesce((v_before->>v_type)::int, 0)
      );
    end loop;

    created := v_created;
    existing := greatest(0, posted - v_created);
    return next;
  end loop;
end;
$function$;

-- Every company at once, for whoever wants that. From the SQL Editor (no
-- signed-in user) it covers all companies; from the app it covers the
-- companies the caller belongs to.
create or replace function public.gl_backfill_all_documents(
  p_from timestamptz default null
)
returns table (
  company_id uuid,
  company_name text,
  document text,
  posted int,
  created int,
  existing int,
  failed int
)
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_company record;
  v_row     record;
begin
  for v_company in
    select c.id, c.name
      from public.companies c
     where (auth.uid() is null
            or (public.is_company_member(c.id)
                and public.has_permission(c.id, 'accounting.manage')))
       and public.gl_ready(c.id)
     order by c.name
  loop
    for v_row in
      select * from public.gl_backfill_company_documents(v_company.id, p_from)
    loop
      company_id := v_company.id;
      company_name := v_company.name;
      document := v_row.document;
      posted := v_row.posted;
      created := v_row.created;
      existing := v_row.existing;
      failed := v_row.failed;
      return next;
    end loop;
  end loop;
end;
$function$;

-- إعادة المنح بعد كل create or replace (تريجر 075 بيسحب EXECUTE من public
-- على أي دالة جديدة، والمنح لـauthenticated لازم يتكتب صريح في نفس الملف).
revoke all on function public.gl_backfill_company_documents(uuid, timestamptz)
  from public, anon;
grant execute on function public.gl_backfill_company_documents(uuid, timestamptz)
  to authenticated;
revoke all on function public.gl_backfill_all_documents(timestamptz) from public, anon;
grant execute on function public.gl_backfill_all_documents(timestamptz) to authenticated;

-- ---------------------------------------------------------------------------
-- الدوال القديمة من 074: نفس الاسم، جسم جديد بينادي النسخة الكاملة
-- ---------------------------------------------------------------------------
-- ليه ده أنضف من سحب الـgrant؟
--   * سحب المنح بيسيب الدالة الناقصة موجودة، وأي منح مستقبلي أو نداء من
--     SQL Editor يرجع لنفس الـbackfill الناقص (من غير مردودات مشتريات
--     ولا مرتبات) — يعني الباج يفضل مستخبي.
--   * الجسم الجديد بيخلي فيه **تنفيذ واحد** بس للـbackfill: أي تصليح جاي
--     بيحصل في `gl_backfill_all_documents` وبيوصل للقديمة تلقائيًا.
--   * التوقيع والمخرجات زي ما هي (posted/failed بس)، فالعميل الحالي مش
--     هيتكسر، وفحص `accounting.manage` بيتطبق جوه الدالة الجديدة فبيغطي
--     القديمة كمان. اللي عايز `created`/`existing` بينادي الدالة الجديدة.

create or replace function public.gl_backfill_company(
  p_company_id uuid,
  p_from timestamptz default null
)
returns table (document text, posted int, failed int)
language plpgsql
security definer
set search_path = public
as $function$
begin
  -- نفس استثناء الـSQL Editor/service_role (و`anon` مسحوب منها المنح).
  if not (auth.uid() is null
          or (public.is_company_member(p_company_id)
              and public.has_permission(p_company_id, 'accounting.manage'))) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;
  return query
    select d.document, d.posted, d.failed
      from public.gl_backfill_company_documents(p_company_id, p_from) d;
end;
$function$;

create or replace function public.gl_backfill_all(
  p_from timestamptz default null
)
returns table (
  company_id uuid,
  company_name text,
  document text,
  posted int,
  failed int
)
language plpgsql
security definer
set search_path = public
as $function$
begin
  return query
    select d.company_id, d.company_name, d.document, d.posted, d.failed
      from public.gl_backfill_all_documents(p_from) d;
end;
$function$;

revoke all on function public.gl_backfill_company(uuid, timestamptz) from public, anon;
grant execute on function public.gl_backfill_company(uuid, timestamptz) to authenticated;
revoke all on function public.gl_backfill_all(timestamptz) from public, anon;
grant execute on function public.gl_backfill_all(timestamptz) to authenticated;

do $$
declare
  v_n    int;
  v_def  text;
begin
  select count(*) into v_n from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('gl_backfill_company_documents', 'gl_backfill_all_documents');
  if v_n <> 2 then
    raise exception 'expected 2 backfill functions, found %', v_n;
  end if;

  select count(*) into v_n from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('gl_backfill_company', 'gl_backfill_all');
  if v_n <> 2 then
    raise exception 'old backfill wrappers missing, found %', v_n;
  end if;

  -- الفحص بيقرا تعريف الدالة نفسها: شرط accounting.manage + استثناء uid null.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'gl_backfill_company_documents';
  if position('accounting.manage' in v_def) = 0
     or position('auth.uid() is null' in v_def) = 0 then
    raise exception 'gl_backfill_company_documents lost its permission guard';
  end if;

  -- anon ممنوع ياخد EXECUTE: الطلب المجهول uid بتاعه null، فلو خد EXECUTE
  -- هيعدي من استثناء الـSQL Editor.
  if has_function_privilege('anon',
       (select p.oid from pg_proc p
          join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public'
           and p.proname = 'gl_backfill_company_documents'
         limit 1), 'EXECUTE') then
    raise exception 'anon must not execute gl_backfill_company_documents';
  end if;
  if not has_function_privilege('authenticated',
       (select p.oid from pg_proc p
          join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public'
           and p.proname = 'gl_backfill_company_documents'
         limit 1), 'EXECUTE') then
    raise exception 'authenticated lost EXECUTE on gl_backfill_company_documents';
  end if;

  raise notice 'document backfill ready';
end $$;

notify pgrst, 'reload schema';

commit;
