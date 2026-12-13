-- supabase/checks/verify_uncollected_matches_balances.sql
--
-- اختبار الحالة اللي اتحددت في شركة اختبار: أربع إشعارات دائنة (30 + 30 + 30 +
-- 15 = 105.00) خصمت من أرصدة العملاء ومش داخلة في «غير محصل على الفواتير».
-- بعد ميجريشن 058، الرقم المفروض يساوي مجموع أرصدة العملاء: 354,603.50.
--
-- قراءة فقط. بيتنفّذ بعد 058، وبيطلع صف واحد: القديم، الجديد، أرصدة العملاء،
-- الفرق، والحكم.

with cfg as (
  select 'c1e86976-6aa6-4878-bc82-5dbae0633848'::uuid as company_id
),
totals as (
  select public.sales_uncollected_total((select company_id from cfg)) as j
),
balances as (
  select coalesce(sum(c.balance), 0) as balances_total
    from public.customers c
   where c.company_id = (select company_id from cfg)
)
select
  (t.j ->> 'uncollected_gross')::numeric        as "المستحق قبل الخصم",
  (t.j ->> 'credit_notes_total')::numeric       as "إشعارات دائنة",
  (t.j ->> 'uncollected_total')::numeric        as "غير محصل بعد الإصلاح",
  b.balances_total                              as "أرصدة العملاء",
  (t.j ->> 'uncollected_total')::numeric - b.balances_total as "الفرق",
  case
    when abs((t.j ->> 'uncollected_total')::numeric - b.balances_total) < 0.01
      then 'PASS'
    else 'FAIL'
  end                                           as "الحكم",
  (t.j ->> 'invoices_with_due')::bigint          as "فواتير عليها متبقي"
from totals t
cross join balances b;
