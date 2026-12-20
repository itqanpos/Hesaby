-- ============================================================================
-- 202612201600_treasury_balance_verify.sql
--
-- قراءة فقط. مفيش أي كتابة. شغّلها قبل الميجريشن وبعده.
--
-- التعريفين محسوبين هنا صريحين (مش من الـview)، فالأرقام قابلة للمقارنة في
-- أي وقت:
--   old = الجمع بالـtreasury_id (اللي الشاشة بتعرضه دلوقتي)
--   new = الجمع بالـaccount_id (اللي الشاشة هتعرضه بعد الميجريشن)
-- ============================================================================

-- 1) كل خزنة في كل الشركات: القديم، الجديد، والفرق
with old_b as (
  select t.id as treasury_id,
         coalesce(sum(case when ct.direction = 'in' then ct.amount
                           when ct.direction = 'out' then -ct.amount
                           else 0 end), 0)::numeric(14,2) as balance,
         count(ct.id) as movements
    from public.treasuries t
    left join public.cash_transactions ct on ct.treasury_id = t.id
   group by t.id
),
new_b as (
  select t.id as treasury_id,
         coalesce(sum(case when ct.direction = 'in' then ct.amount
                           when ct.direction = 'out' then -ct.amount
                           else 0 end), 0)::numeric(14,2) as balance,
         count(ct.id) as movements
    from public.treasuries t
    left join public.cash_transactions ct
      on ct.account_id = t.cash_account_id
     and ct.company_id = t.company_id
   group by t.id
)
select c.name                                as company,
       c.id                                  as company_id,
       t.kind,
       t.name                                as treasury,
       t.cash_account_id,
       o.balance                             as old_balance,
       n.balance                             as new_balance,
       (n.balance - o.balance)               as diff,
       o.movements                           as old_movements,
       n.movements                           as new_movements
  from public.treasuries t
  join public.companies c on c.id = t.company_id
  left join old_b o on o.treasury_id = t.id
  left join new_b n on n.treasury_id = t.id
 order by c.name, t.kind, t.name;

-- 2) ملخص لكل شركة: هل الأرقام هتتغيّر؟
with old_b as (
  select t.company_id,
         coalesce(sum(case when ct.direction = 'in' then ct.amount
                           when ct.direction = 'out' then -ct.amount
                           else 0 end), 0)::numeric(14,2) as balance
    from public.treasuries t
    left join public.cash_transactions ct on ct.treasury_id = t.id
   group by t.company_id
),
new_b as (
  select t.company_id,
         coalesce(sum(case when ct.direction = 'in' then ct.amount
                           when ct.direction = 'out' then -ct.amount
                           else 0 end), 0)::numeric(14,2) as balance
    from public.treasuries t
    left join public.cash_transactions ct
      on ct.account_id = t.cash_account_id
     and ct.company_id = t.company_id
   group by t.company_id
)
select c.id as company_id, c.name as company,
       o.balance as old_total, n.balance as new_total,
       (n.balance - o.balance) as diff
  from public.companies c
  left join old_b o on o.company_id = c.id
  left join new_b n on n.company_id = c.id
 where coalesce(n.balance,0) <> coalesce(o.balance,0)
 order by abs(coalesce(n.balance,0) - coalesce(o.balance,0)) desc;

-- 3) إثبات شركة محمد b81c68cb: لازم صفر صفوف هنا (مفيش أي خزنة بتتغير)
with old_b as (
  select t.id as treasury_id,
         coalesce(sum(case when ct.direction = 'in' then ct.amount
                           when ct.direction = 'out' then -ct.amount
                           else 0 end), 0)::numeric(14,2) as balance
    from public.treasuries t
    left join public.cash_transactions ct on ct.treasury_id = t.id
   group by t.id
),
new_b as (
  select t.id as treasury_id,
         coalesce(sum(case when ct.direction = 'in' then ct.amount
                           when ct.direction = 'out' then -ct.amount
                           else 0 end), 0)::numeric(14,2) as balance
    from public.treasuries t
    left join public.cash_transactions ct
      on ct.account_id = t.cash_account_id
     and ct.company_id = t.company_id
   group by t.id
)
select c.id as company_id, c.name as company,
       t.id as treasury_id, t.name as treasury,
       o.balance as old_balance, n.balance as new_balance
  from public.treasuries t
  join public.companies c on c.id = t.company_id
  left join old_b o on o.treasury_id = t.id
  left join new_b n on n.treasury_id = t.id
 -- شركة محمد: بادئة المعرّف b81c68cb (الـuuid الكامل يتأكد من القاعدة)
 where c.id::text like 'b81c68cb%'
   and coalesce(o.balance,0) <> coalesce(n.balance,0);

-- 4) سبب الفرق: حركات على حساب خزنة بـtreasury_id ناقص أو مختلف
select ct.company_id,
       ct.account_id,
       t_by_account.name            as treasury_by_account,
       ct.treasury_id,
       t_by_id.name                 as treasury_by_id,
       count(*)                     as movements,
       sum(case when ct.direction = 'in' then ct.amount
                else -ct.amount end)::numeric(14,2) as net
  from public.cash_transactions ct
  join public.treasuries t_by_account on t_by_account.cash_account_id = ct.account_id
  left join public.treasuries t_by_id on t_by_id.id = ct.treasury_id
 where ct.treasury_id is null
    or ct.treasury_id <> t_by_account.id
 group by ct.company_id, ct.account_id, t_by_account.name, ct.treasury_id, t_by_id.name
 order by abs(sum(case when ct.direction = 'in' then ct.amount
                       else -ct.amount end)) desc;

-- 5) حركات مربوطة بخزنة لكن على حساب تاني (الاتجاه المعاكس)
select ct.company_id, ct.treasury_id, t.name as treasury,
       ct.account_id, ca.name as account, ca.type,
       count(*) as movements,
       sum(case when ct.direction = 'in' then ct.amount
                else -ct.amount end)::numeric(14,2) as net
  from public.cash_transactions ct
  join public.treasuries t on t.id = ct.treasury_id
  left join public.cash_accounts ca on ca.id = ct.account_id
 where ct.account_id <> t.cash_account_id
 group by ct.company_id, ct.treasury_id, t.name, ct.account_id, ca.name, ca.type
 order by abs(sum(case when ct.direction = 'in' then ct.amount
                       else -ct.amount end)) desc;
