-- ============================================================================
-- Migration : 202612140079_gl_opening_balances.sql
-- Purpose   : Opening balances, as one balanced entry dated the first day of
--             the company's fiscal year.
--
-- A shop that starts using the app mid-life has stock, cash, customers and
-- suppliers already. Without an opening entry the balance sheet starts at zero
-- and the trial balance never ties to reality.
--
-- How it works
--   * gl_post_opening_balances(company, as_of, lines) posts ONE entry with
--     source_type 'opening' and source_id = the company id, so a second run
--     returns the same entry instead of posting twice.
--   * It refuses an entry that does not balance, and refuses a line on a
--     grouping or inactive account (the same rules as any other entry).
--   * Changing the opening balances is gl_reverse_entry on the existing one,
--     then post again: the journal keeps both, nothing is deleted.
--   * as_of defaults to the first day of the fiscal year. It is taken as a
--     date, and stored at noon local so it cannot slip a day across timezones.
--
-- Safe to run more than once.
-- ============================================================================

begin;

create or replace function public.gl_opening_entry_id(p_company_id uuid)
returns uuid
language sql
stable
security definer
set search_path = public
as $function$
  select id
    from public.gl_journal_entries
   where company_id = p_company_id
     and source_type = 'opening'
     and source_id = p_company_id
     and reversal_of is null
     and reversed_by is null
   limit 1;
$function$;

-- The state of the opening entry: when it was posted, and how much is on each
-- side. An empty result means no opening balances yet.
create or replace function public.gl_opening_balances(p_company_id uuid)
returns table (
  entry_id uuid,
  entry_date timestamptz,
  entry_no bigint,
  debit_total numeric,
  credit_total numeric
)
language sql
stable
security definer
set search_path = public
as $function$
  select e.id,
         e.entry_date,
         e.entry_no,
         coalesce(sum(l.debit), 0),
         coalesce(sum(l.credit), 0)
    from public.gl_journal_entries e
    left join public.gl_journal_lines l on l.entry_id = e.id
   where e.id = public.gl_opening_entry_id(p_company_id)
   group by e.id, e.entry_date, e.entry_no;
$function$;

create or replace function public.gl_post_opening_balances(
  p_company_id uuid,
  p_lines jsonb,
  p_as_of date default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_existing uuid;
  v_date     date;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_existing := public.gl_opening_entry_id(p_company_id);
  if v_existing is not null then
    return v_existing;
  end if;

  v_date := coalesce(p_as_of, public.gl_fiscal_year_start(p_company_id, current_date));

  -- Noon, so the entry cannot fall on the day before in another timezone.
  return public._gl_post_entry_core(
    p_company_id,
    (v_date::timestamp + interval '12 hours') at time zone 'UTC',
    'opening',
    p_company_id,
    p_lines,
    'أرصدة افتتاحية ' || to_char(v_date, 'YYYY-MM-DD'),
    null
  );
end;
$function$;

revoke all on function public.gl_opening_entry_id(uuid) from public, anon, authenticated;
revoke all on function public.gl_opening_balances(uuid) from public, anon;
revoke all on function public.gl_post_opening_balances(uuid, jsonb, date) from public, anon;
grant execute on function public.gl_opening_balances(uuid) to authenticated;
grant execute on function public.gl_post_opening_balances(uuid, jsonb, date) to authenticated;

do $$
declare v_n int;
begin
  select count(*) into v_n from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('gl_opening_entry_id', 'gl_opening_balances',
                       'gl_post_opening_balances');
  if v_n <> 3 then
    raise exception 'expected 3 opening-balance functions, found %', v_n;
  end if;
  raise notice 'opening balance functions ready';
end $$;

commit;
