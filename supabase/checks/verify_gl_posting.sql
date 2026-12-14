-- ============================================================================
-- verify_gl_posting.sql — read-only. Run it after 202612140002.
-- Nothing here writes: every query is a select.
-- ============================================================================

-- 1) كل شركة: عدد حسابات دليلها، وعدد القيود المرحّلة
select c.name as company,
       (select count(*) from public.gl_accounts a where a.company_id = c.id) as accounts,
       (select count(*) from public.gl_journal_entries e where e.company_id = c.id) as entries
  from public.companies c
 order by c.name;

-- 2) قيود مش متوازنة (المفروض صفر صف)
select e.company_id, e.entry_no, e.source_type, e.status,
       sum(l.debit) as debit, sum(l.credit) as credit
  from public.gl_journal_entries e
  join public.gl_journal_lines l on l.entry_id = e.id
 group by e.company_id, e.id, e.entry_no, e.source_type, e.status
having sum(l.debit) <> sum(l.credit);

-- 3) مستندات مؤكدة من غير قيد (المفروض صفر صف) — للشركات اللي عندها دليل
select 'sale' as document, s.company_id, count(*) as missing
  from public.sales s
 where s.status = 'confirmed'
   and exists (select 1 from public.gl_accounts a where a.company_id = s.company_id)
   and not exists (select 1 from public.gl_journal_entries e
                    where e.company_id = s.company_id and e.source_type = 'sale'
                      and e.source_id = s.id)
 group by s.company_id
union all
select 'purchase', p.company_id, count(*)
  from public.purchases p
 where p.status = 'confirmed'
   and exists (select 1 from public.gl_accounts a where a.company_id = p.company_id)
   and not exists (select 1 from public.gl_journal_entries e
                    where e.company_id = p.company_id and e.source_type = 'purchase'
                      and e.source_id = p.id)
 group by p.company_id;

-- 4) ميزان المراجعة لكل شركة: المفروض المدين = الدائن
select c.name as company,
       t.debit_total, t.credit_total, t.debit_total - t.credit_total as difference
  from public.companies c
  cross join lateral (
    select coalesce(sum(r.closing_debit), 0) as debit_total,
           coalesce(sum(r.closing_credit), 0) as credit_total
      from public.gl_trial_balance(c.id, date '2000-01-01', current_date) r
  ) t
 where exists (select 1 from public.gl_accounts a where a.company_id = c.id)
 order by c.name;

-- 5) الميزانية لكل شركة: المفروض الفرق صفر
select c.name as company, b.assets, b.liabilities_equity,
       b.assets - b.liabilities_equity as imbalance
  from public.companies c
  cross join lateral (
    select coalesce(sum(r.amount) filter (where r.section = 'asset'), 0) as assets,
           coalesce(sum(r.amount) filter (where r.section in ('liability', 'equity')), 0)
             as liabilities_equity
      from public.gl_balance_sheet(c.id, current_date) r
  ) b
 where exists (select 1 from public.gl_accounts a where a.company_id = c.id)
 order by c.name;
