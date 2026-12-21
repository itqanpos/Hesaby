-- ============================================================================
-- 202612191400_gl_account_ledger_and_unposted.sql
--
-- الهجرة دي بتثبّت في الريبو دالتين كانت موجودة على الإنتاج **بدون** أي migration
-- في الريبو (schema drift) — الشاشتين اللي بينادوهم (دفتر الأستاذ لحركة حساب،
-- وسطر «X حركة كاش مش مرحّلة») كانوا هيقعوا على أي بناء جديد من الريبو.
--
-- التعريف مأخوذ حرفيًا من pg_get_functiondef على قاعدة الإنتاج (19 ديسمبر 2026،
-- 18:01 EET) — نفس التوقيع، نفس الجسم، نفس STABLE SECURITY DEFINER وsearch_path.
-- CREATE OR REPLACE، فآمن يتنفّذ أكتر من مرة، ومش بيلمس أي داتا.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.gl_account_ledger(p_company_id uuid, p_account_code text, p_from date, p_to date)
 RETURNS TABLE(entry_id uuid, entry_no bigint, entry_date timestamp with time zone, source_type text, memo text, debit numeric, credit numeric, running numeric, opening_balance numeric, normal_side text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with account as (
    select a.id, a.normal_side
      from public.gl_accounts a
     where a.company_id = p_company_id
       and a.code = p_account_code
     limit 1
  ),
  opening as (
    select coalesce(
             sum(
               case when (select normal_side from account) = 'debit'
                    then l.debit - l.credit
                    else l.credit - l.debit
               end
             ), 0) as amount
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and l.account_id = (select id from account)
       and e.status = 'posted'
       and e.reversal_of is null
       and (e.entry_date::date) < p_from
  ),
  rows_in_window as (
    select e.id            as entry_id,
           e.entry_no      as entry_no,
           e.entry_date    as entry_date,
           e.source_type   as source_type,
           coalesce(l.memo, e.memo) as memo,
           l.debit         as debit,
           l.credit        as credit,
           case when (select normal_side from account) = 'debit'
                then l.debit - l.credit
                else l.credit - l.debit
           end             as delta,
           l.line_no       as line_no
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and l.account_id = (select id from account)
       and e.status = 'posted'
       and e.reversal_of is null
       and (e.entry_date::date) >= p_from
       and (e.entry_date::date) <= p_to
  )
  select r.entry_id,
         r.entry_no,
         r.entry_date,
         r.source_type,
         r.memo,
         r.debit,
         r.credit,
         (select amount from opening)
           + sum(r.delta) over (
               order by r.entry_date, r.entry_no, r.line_no
               rows between unbounded preceding and current row
             ) as running,
         (select amount from opening) as opening_balance,
         (select normal_side from account) as normal_side
    from rows_in_window r
   order by r.entry_date, r.entry_no, r.line_no;
$function$;


CREATE OR REPLACE FUNCTION public.gl_unposted_cash_movements(p_company_id uuid)
 RETURNS TABLE(source_type text, movements bigint, amount numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with movements as (
    select ct.id,
           ct.source_id,
           ct.source_type,
           ct.amount,
           -- الدفتر بيسمّي نفس الحركة باسم تاني: الحركة اليدوية بتترحّل
           -- كـcash_manual، والعهد كـcustody_transfer، والراتب كـpayroll.
           -- من غير المطابقة دي كل حركة يدوية كانت تطلع «بلا قيد» غلط.
           case ct.source_type
             when 'manual' then 'cash_manual'
             when 'custody_transfer_in' then 'custody_transfer'
             when 'custody_transfer_out' then 'custody_transfer'
             when 'salary' then 'payroll'
             else ct.source_type
           end as gl_source_type
      from public.cash_transactions ct
     where ct.company_id = p_company_id
  )
  select m.source_type,
         count(*)       as movements,
         sum(m.amount)  as amount
    from movements m
   where not exists (
     select 1
       from public.gl_journal_entries e
      where e.company_id = p_company_id
        and e.status = 'posted'
        -- القيود بتخزّن رقم المستند مش رقم حركة الخزنة دايمًا، فبنقبل
        -- الاتنين: مصدر المستند ورقم الحركة نفسه.
        and e.source_id in (m.source_id, m.id)
        and (
          e.source_type = m.gl_source_type
          -- الراتب بيتحول لـpayroll أو payroll_payment حسب المسار.
          or (m.source_type = 'salary'
              and e.source_type in ('payroll', 'payroll_payment'))
          -- قيد الأرصدة الافتتاحية مربوط بالشركة نفسها مش بصف الخزنة،
          -- فبنطابقه بوجود قيد opening مرحّل للشركة.
          or (m.source_type = 'opening' and e.source_type = 'opening')
        )
   )
   group by m.source_type
   order by 2 desc;
$function$

