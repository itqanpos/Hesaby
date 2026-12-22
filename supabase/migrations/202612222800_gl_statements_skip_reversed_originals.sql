-- ============================================================================
-- Migration : 202612222800_gl_statements_skip_reversed_originals.sql
-- Purpose   : gl_income_statement و gl_balance_sheet يستبعدوا القيد الأصلي
--             المعكوس كمان، مش قيد العكس بس.
--
-- الوضع قبل: الفلتر كان `e.reversal_of is null` — بيشيل قيد العكس، وبيسيب
-- الأصلي. الأصلي دلوقتي بيتشال بشرط `e.status = 'posted'` لأنه بيتعلّم
-- 'reversed' وقت العكس، والقياس على الحي (22 ديسمبر) أكد:
--   reversed entries = 3 في شركتين · posted+reversed_by not null = 0
-- فالأرقام المعروضة صح النهاردة.
--
-- ليه التعديل برضه: لو أي كود كتب عكس وساب الأصلي 'posted'، التقريرين
-- هيعدّوا القيد مرتين. سطر واحد بيقفل الباب ده بدون تغيير أي رقم.
--
-- الأرقام بعد التعديل لازم تفضل حرف بحرف:
--   c1e86976 (2026-12) صافي 821.9535 · da2a1f54 (2026-12) صافي -139.0000
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.gl_income_statement(p_company_id uuid, p_from date, p_to date)
 RETURNS TABLE(code text, name text, kind text, amount numeric)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select a.code,
         a.name,
         a.kind,
         sum(case when a.kind = 'revenue'
                  then l.credit - l.debit
                  else l.debit - l.credit end)
    from public.gl_accounts a
    join public.gl_journal_lines l on l.account_id = a.id
    join public.gl_journal_entries e on e.id = l.entry_id
   where a.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
       and e.reversed_by is null
     and e.entry_date::date >= p_from
     and e.entry_date::date <= p_to
   group by a.id, a.code, a.name, a.kind
  having sum(case when a.kind = 'revenue'
                  then l.credit - l.debit
                  else l.debit - l.credit end) <> 0
   order by a.code;
$function$;

CREATE OR REPLACE FUNCTION public.gl_balance_sheet(p_company_id uuid, p_as_of date)
 RETURNS TABLE(section text, code text, name text, amount numeric, sort_key integer)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_fy_start date;
  v_prior    numeric;
  v_current  numeric;
begin
  v_fy_start := public.gl_fiscal_year_start(p_company_id, p_as_of);

  return query
  select case a.kind
           when 'asset' then 'asset'
           when 'liability' then 'liability'
           else 'equity'
         end,
         a.code,
         a.name,
         case when a.kind = 'asset'
              then sum(l.debit - l.credit)
              else sum(l.credit - l.debit)
         end,
         (case a.kind when 'asset' then 1 when 'liability' then 2 else 3 end) * 1000
           + row_number() over (order by a.code)::int
    from public.gl_accounts a
    join public.gl_journal_lines l on l.account_id = a.id
    join public.gl_journal_entries e on e.id = l.entry_id
   where a.company_id = p_company_id
     and a.kind in ('asset', 'liability', 'equity')
     and e.status = 'posted'
       and e.reversal_of is null
       and e.reversed_by is null
     and e.entry_date::date <= p_as_of
   group by a.id, a.kind, a.code, a.name
  having sum(l.debit - l.credit) <> 0;

  select coalesce(sum(l.credit - l.debit), 0) into v_prior
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
       and e.reversed_by is null
     and e.entry_date::date < v_fy_start;

  select coalesce(sum(l.credit - l.debit), 0) into v_current
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
       and e.reversed_by is null
     and e.entry_date::date >= v_fy_start
     and e.entry_date::date <= p_as_of;

  if v_prior <> 0 then
    return query select 'equity'::text, '3299'::text,
      'أرباح سنوات سابقة غير مقفلة'::text, v_prior, 3300;
  end if;
  if v_current <> 0 then
    return query select 'equity'::text, '3298'::text,
      'صافي ربح الفترة'::text, v_current, 3301;
  end if;
  return;
end;
$function$;

commit;
