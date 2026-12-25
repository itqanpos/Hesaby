-- rollback: 202612253200_gl_balance_sheet_show_zero_accounts.sql
-- بيرجّع gl_balance_sheet لنسخة الحي (inner join + having <> 0).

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
