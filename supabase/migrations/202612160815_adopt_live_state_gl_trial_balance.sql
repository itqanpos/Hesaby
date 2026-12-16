-- ============================================================================
-- Migration : 202612160815_adopt_live_state_gl_trial_balance.sql
-- Purpose   : **adopt live state** — تسجيل `gl_trial_balance` كما هي على اللايف.
--
--             الفرق الوحيد عن النسخة اللي في `202612140072_gl_posting_and_reports`
--             سطر واحد: `and e.reversal_of is null` في CTE بتاعة القيود.
--             السطر ده صح: القيد المعكوس بيتسجل بقيد عكسي، فمن غير الشرط ده
--             القيد الأصلي والمعكوس بيتحسبوا مرتين ورصيد الحساب يطلع غلط.
--             يعني اللايف أحسن من الريبو، والريبو متأخر.
--
--             **نسخ أمين، مش تحسين.** التعريف تحت منقول من
--             `pg_get_functiondef('public.gl_trial_balance')` **حرفيًا**، بنفس
--             الفواصل والمسافات. مفيش تعديل عليه، وأي تحسين مستقبلي يبقى في
--             ميجريشن تانية منفصلة.
--
-- Source    : pg_get_functiondef من اللايف (Supabase project
--             emvqitmpdkkuyjzegyxf)، مسحوب 2026-12-16.
--             التعريف الأصلي: gl_trial_balance_live_definition (2114 بايت).
--
-- ملاحظة: التعريف مش مكتوب فيه `SECURITY INVOKER` لأن ده الافتراضي في
--         بوستجريس، و`pg_get_functiondef` مابيطبعهوش. السلوك هو هو.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.gl_trial_balance(p_company_id uuid, p_from date, p_to date)
 RETURNS TABLE(code text, name text, kind text, normal_side text, opening_debit numeric, opening_credit numeric, period_debit numeric, period_credit numeric, closing_debit numeric, closing_credit numeric)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with lines as (
    select l.account_id,
           e.entry_date::date as entry_date,
           l.debit,
           l.credit
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and e.status = 'posted'
       and e.reversal_of is null
  ),
  agg as (
    select a.id,
           a.code,
           a.name,
           a.kind,
           a.normal_side,
           coalesce(sum(case when li.entry_date < p_from
                             then li.debit else 0 end), 0) as od,
           coalesce(sum(case when li.entry_date < p_from
                             then li.credit else 0 end), 0) as oc,
           coalesce(sum(case when li.entry_date >= p_from and li.entry_date <= p_to
                             then li.debit else 0 end), 0) as pd,
           coalesce(sum(case when li.entry_date >= p_from and li.entry_date <= p_to
                             then li.credit else 0 end), 0) as pc
      from public.gl_accounts a
      left join lines li on li.account_id = a.id
     where a.company_id = p_company_id
     group by a.id, a.code, a.name, a.kind, a.normal_side
  )
  select agg.code,
         agg.name,
         agg.kind,
         agg.normal_side,
         (case when agg.od - agg.oc > 0 then agg.od - agg.oc else 0 end),
         (case when agg.oc - agg.od > 0 then agg.oc - agg.od else 0 end),
         agg.pd,
         agg.pc,
         (case when (agg.od - agg.oc) + (agg.pd - agg.pc) > 0
               then (agg.od - agg.oc) + (agg.pd - agg.pc) else 0 end),
         (case when (agg.oc - agg.od) + (agg.pc - agg.pd) > 0
               then (agg.oc - agg.od) + (agg.pc - agg.pd) else 0 end)
    from agg
   order by agg.code;
$function$
;
-- ---------------------------------------------------------------------------
-- تحقّق: الشرط لازم يكون جوّه الجسم المخزّن بعد الإنشاء.
-- لو اللايف اترجّع لنسخة قديمة، الميجريشن تفشل بدل ما تسجّل جسم غلط.
-- ---------------------------------------------------------------------------
do $$
begin
  if position(
       'reversal_of is null'
       in pg_get_functiondef('public.gl_trial_balance(uuid,date,date)'::regprocedure)
     ) = 0 then
    raise exception 'adopt_live_state: gl_trial_balance مالوش شرط reversal_of is null';
  end if;
end $$;

commit;
