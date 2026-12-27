-- ============================================================================
-- تشخيص : stock_gap_diagnostic.sql
-- الغرض  : ليه رقم «متاح» في نقطة البيع مش مطابق لرقم «في المخزن» في شاشة
--          المخزون لنفس الصنف.
--
-- الرقمان بيقيسوا حاجتين مختلفين:
--   • نقطة البيع: `warehouse_balances` = مجموع حركات المخزن الرئيسي المختار.
--   • المخزون «في المخزن»: `inventory_balances.quantity_on_hand` = رصيد الفرع
--     (كل المخازن غير مخازن العهد)، و«مع المناديب» = حركات مخازن rep_custody.
-- لو الفرع فيه مخزن رئيسي واحد الرقمين المفروض يتساووا. أي فرق بينهم =
-- انحراف بين دفتر الحركات والرصيد اللي بيتكتب منه.
--
-- قراءة فقط: مفيش أي كتابة ولا تعديل.
-- التشغيل:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v company_id=<uuid> -v product_name='سكر' -f stock_gap_diagnostic.sql
-- ============================================================================

\set ON_ERROR_STOP on

begin read only;

\if :{?company_id}
\else
\echo 'لازم -v company_id=<uuid>'
\quit
\endif

\if :{?product_name}
\else
\set product_name 'سكر'
\endif

select set_config('diag.company_id', :'company_id', true);
select set_config('diag.product_name', :'product_name', true);

-- (1) الصنف وأرصدته في كل مكان
with p as (
  select id, name from public.products
   where company_id = current_setting('diag.company_id')::uuid
     and name ilike '%' || current_setting('diag.product_name') || '%'
)
select 'branch_balance' as source,
       b.branch_id::text as scope_id,
       b.quantity_on_hand::numeric as qty
  from public.inventory_balances b
  join p on p.id = b.product_id
union all
select 'warehouse_ledger' as source,
       w.id::text || ' (' || w.name || ' / ' || w.kind || ')' as scope_id,
       wb.quantity_on_hand::numeric as qty
  from public.warehouse_balances wb
  join public.warehouses w on w.id = wb.warehouse_id
  join p on p.id = wb.product_id
order by source, scope_id;

-- (2) حركات مخزنها في فرع غير فرع الحركة — دي بتتعد في المخزن ومش بتتعد
--     في رصيد الفرع.
with p as (
  select id, name from public.products
   where company_id = current_setting('diag.company_id')::uuid
     and name ilike '%' || current_setting('diag.product_name') || '%'
)
select sm.created_at,
       sm.movement_type,
       sm.quantity,
       sm.branch_id  as movement_branch,
       w.branch_id   as warehouse_branch,
       w.kind,
       sm.reference_type
  from public.stock_movements sm
  join public.warehouses w on w.id = sm.warehouse_id
  join p on p.id = sm.product_id
 where sm.company_id = current_setting('diag.company_id')::uuid
   and (w.branch_id is distinct from sm.branch_id
        or w.kind = 'rep_custody')
 order by sm.created_at;

-- (3) الفرق الصافي: دفتر المخازن الرئيسية ناقص رصيد الفرع
with p as (
  select id, name from public.products
   where company_id = current_setting('diag.company_id')::uuid
     and name ilike '%' || current_setting('diag.product_name') || '%'
),
wh as (
  select wb.product_id, sum(wb.quantity_on_hand) as qty
    from public.warehouse_balances wb
    join public.warehouses w on w.id = wb.warehouse_id
   where w.kind = 'main'
   group by wb.product_id
)
select p.name,
       coalesce(wh.qty, 0)                 as main_warehouses_total,
       coalesce(b.quantity_on_hand, 0)     as branch_balance,
       coalesce(wh.qty, 0)
         - coalesce(b.quantity_on_hand, 0) as gap
  from p
  left join wh on wh.product_id = p.id
  left join public.inventory_balances b
         on b.product_id = p.id
        and b.company_id = current_setting('diag.company_id')::uuid;

rollback;
