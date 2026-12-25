-- ============================================================================
-- 202612253200_gl_balance_sheet_show_zero_accounts.sql
--
-- **عيب عرض (المحاسب، ٢٥ ديسمبر):** الميزانية كانت بتخفي أي حساب رصيده صفر،
-- فحساب «النقدية بالخزنة 1101» اختفى من الميزانية خالص بدل ما يظهر بصفر.
-- المستخدم بيقرا الاختفاء كأن الحساب مش موجود، أو كأن الفلوس ضاعت.
--
-- السبب في الدالة: `join` على سطور القيود (مش `left join`) و`having sum <> 0`
-- — فالحساب اللي مالوش سطور ما بيوصلش للنتيجة أصلاً.
--
-- **عرض بس:** مفيش أي رقم بيتغيّر. الحسابات اللي ليها رصيد بتطلع بنفس قيمتها
-- بالحرف، وبس الحسابات الصفرية بقت تبان بصفر.
-- ============================================================================

begin;

create or replace function public.gl_balance_sheet(p_company_id uuid, p_as_of date)
returns table(section text, code text, name text, amount numeric, sort_key integer)
language plpgsql
stable
set search_path to 'public'
as $function$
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
              then coalesce(sum(l.debit - l.credit), 0)
              else coalesce(sum(l.credit - l.debit), 0)
         end,
         (case a.kind when 'asset' then 1 when 'liability' then 2 else 3 end) * 1000
           + row_number() over (order by a.code)::int
    from public.gl_accounts a
    -- الحركات المرحّلة بس، والشروط جوه الـjoin مش في الـwhere: لو حطيناها
    -- في الـwhere الـleft join بيرجع inner join والحسابات الصفرية تختفي تاني.
    left join (
      select l.account_id, l.debit, l.credit
        from public.gl_journal_lines l
        join public.gl_journal_entries e on e.id = l.entry_id
       where e.company_id = p_company_id
         and e.status = 'posted'
         and e.reversal_of is null
         and e.entry_date::date <= p_as_of
    ) l on l.account_id = a.id
   where a.company_id = p_company_id
     and a.kind in ('asset', 'liability', 'equity')
   group by a.id, a.kind, a.code, a.name;

  select coalesce(sum(l.credit - l.debit), 0) into v_prior
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
     and e.entry_date::date < v_fy_start;

  select coalesce(sum(l.credit - l.debit), 0) into v_current
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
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
