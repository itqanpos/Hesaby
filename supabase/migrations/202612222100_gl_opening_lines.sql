-- ============================================================================
-- Migration : 202612222100_gl_opening_lines.sql
-- Purpose   : سطور القيد الافتتاحي — عشان الشاشة تقدر تعرض الأرقام بالحساب.
--
-- المشكلة اللي بتحلها: `gl_opening_balances` بترجّع 5 أعمدة بس
-- (entry_id, entry_date, entry_no, debit_total, credit_total) — **مفيش أي سطر
-- حساب**. فشاشة الأرصدة الافتتاحية بعد الترحيل بتوري «مرحّل» والإجماليين،
-- ومستحيل المستخدم يشوف المخزون ولا العملاء ولا النقدية ولا الموردين.
--
-- **فحص العضوية إجباري هنا:** الدالة `security definer`، و`p_company_id`
-- باراميتر بيجي من العميل. من غير الفحص، أي مستخدم داخل يقدر ينده الدالة
-- بمعرّف أي شركة ويقرا أرصدة افتتاحيتها — تسريب بين الشركات. الفحص جوّه
-- الدالة مش في طبقة تانية، لأن `security definer` بتتخطى RLS.
--
-- قراءة بس. مفيش أي كتابة، ومفيش تغيير في `gl_opening_balances` نفسها.
-- آمنة تتشغل أكتر من مرة. مفيش داتا بتتغير.
-- ============================================================================

create or replace function public.gl_opening_lines(p_company_id uuid)
returns table(
  line_no      int,
  account_code text,
  account_name text,
  debit        numeric,
  credit       numeric
)
language plpgsql
stable
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then
    raise exception 'PERMISSION_DENIED: محتاج مستخدم مسجّل' using errcode = '42501';
  end if;
  if not (public.is_company_member(p_company_id) or public.is_platform_admin()) then
    raise exception 'PERMISSION_DENIED: المستخدم مش عضو في الشركة' using errcode = '42501';
  end if;

  return query
    select l.line_no,
           a.code,
           a.name,
           l.debit,
           l.credit
      from public.gl_journal_lines l
      join public.gl_accounts a on a.id = l.account_id
     where l.entry_id = public.gl_opening_entry_id(p_company_id)
     order by l.line_no;
end;
$$;
comment on function public.gl_opening_lines(uuid) is
  'سطور القيد الافتتاحي بالكود والاسم — للعرض بس، بعضوية الشركة. القيد المفتوح من gl_opening_entry_id.';

revoke all on function public.gl_opening_lines(uuid) from public, anon;
grant execute on function public.gl_opening_lines(uuid) to authenticated, service_role;

do $verify$
declare
  v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'gl_opening_lines'
   limit 1;

  if v_def is null then
    raise exception 'gl_opening_lines مش موجودة';
  end if;
  if position('is_company_member' in v_def) = 0 then
    raise exception 'فحص العضوية مش موجود — الدالة هتسرّب بين الشركات';
  end if;
  if position('is_platform_admin' in v_def) = 0 then
    raise exception 'استثناء مدير المنصة مش موجود';
  end if;
  if to_regprocedure('public.gl_opening_entry_id(uuid)') is null then
    raise exception 'gl_opening_entry_id مش موجودة — الدالة الجديدة بتعتمد عليها';
  end if;
end
$verify$;
