-- 202612120020_backfill_warehouse_ids.sql
--
-- المشكلة: الرصيد الحقيقي محسوب على مستوى الفرع (inventory_balances.branch_id)،
-- لكن stock_movements.warehouse_id فاضي في معظم الحركات. وwarehouse_balances
-- (view = sum(stock_movements.quantity) group by warehouse_id) بيطلع ناقص أو
-- سالب، وtransfer_stock بيقرا منه فيقول «المتاح 0».
--
-- الميجريشن ده بينقل الحركات القديمة على المخزن الرئيسي بتاع فرعها. مفيش أي
-- تعديل على الكميات: عدد الصفوف ومجموع الكميات زي ما هما قبل وبعد (الفحص
-- في الآخر بيثبت ده).
--
-- idempotent: بيتشغّل أكتر من مرة بأمان — بيعمل المخزن الناقص بس، وبيحدّث
-- الحركات اللي warehouse_id بتاعها NULL بس.

begin;

-- 0) عمود الفرع لازم يكون موجود على الحركات.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'stock_movements'
      and column_name = 'branch_id'
  ) then
    raise exception 'stock_movements.branch_id مش موجود — وقف وراجع الشكل';
  end if;
end $$;

-- نقطة القطع: الميجريشن بيتحكم في اللي شافه وقت بدئه بس. أي حركة بتتكتب
-- أثناء التشغيل (created_at >= الـcutoff) مش بتلمس ومش بتتحاسب.
create temp table _cutoff on commit drop as select now() as ts;

-- لقطة الثوابت اللي لازم متتغيرش — على الحركات اللي قبل الـcutoff بس.
create temp table _sm_before on commit drop as
select count(*)::bigint as rows, coalesce(sum(quantity), 0)::numeric as qty
from public.stock_movements
where created_at < (select ts from _cutoff);

-- 1) تصليح مخازن العهدة اللي branch_id بتاعها NULL:
--    فرع المندوب من sales_reps، ولو مفيش، أول فرع للشركة.
update public.warehouses w
set branch_id = coalesce(
      (select sr.branch_id from public.sales_reps sr
        where sr.company_id = w.company_id
          and sr.id = w.sales_rep_id
          and sr.branch_id is not null
        limit 1),
      (select b.id from public.branches b
        where b.company_id = w.company_id
        order by b.id
        limit 1)
    )
where w.kind = 'rep_custody'
  and w.branch_id is null;

-- 2) كل فرع عنده بضاعة أو حركات ومفيش عنده مخزن رئيسي: نعمل له واحد.
with branches_in_play as (
  select company_id, branch_id from public.inventory_balances where branch_id is not null
  union
  select company_id, branch_id from public.stock_movements where branch_id is not null
),
missing as (
  select bp.company_id, bp.branch_id
  from branches_in_play bp
  where not exists (
    select 1 from public.warehouses w
    where w.company_id = bp.company_id
      and w.branch_id = bp.branch_id
      and w.kind = 'main'
      and w.is_active is not false
  )
)
insert into public.warehouses (company_id, branch_id, name, kind, is_active)
select m.company_id,
       m.branch_id,
       case
         when not exists (
           select 1 from public.warehouses w2
           where w2.company_id = m.company_id and w2.name = 'المخزن الرئيسي'
         ) then 'المخزن الرئيسي'
         else 'المخزن الرئيسي — ' || left(m.branch_id::text, 8)
       end,
       'main',
       true
from missing m;

-- 3) المخزن الرئيسي المعتمد لكل فرع: الأقدم created_at، ولو تعادل الأقل id.
create temp table _main_wh on commit drop as
select distinct on (w.company_id, w.branch_id)
       w.company_id, w.branch_id, w.id as warehouse_id
from public.warehouses w
where w.kind = 'main'
  and w.is_active is not false
  and w.branch_id is not null
order by w.company_id, w.branch_id, w.created_at nulls last, w.id;

-- 4) مبيعات المندوب: البضاعة خرجت من عهدة المندوب مش من المخزن الرئيسي.
--    حركة sale_out اللي فاتورتها sales_rep_id مش NULL تتودّي على مخزن العهدة
--    بتاع المندوب، ولو مفيش مخزن عهدة ليه بترجع للمخزن الرئيسي في الخطوة اللي بعدها.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='stock_movements' and column_name='reference_type'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='stock_movements' and column_name='reference_id'
  ) then
    raise exception 'stock_movements.reference_type/reference_id مش موجودين — وقف وراجع';
  end if;
end $$;

update public.stock_movements sm
set warehouse_id = cw.warehouse_id
from (
  select s.id as sale_id, min(w.id::text)::uuid as warehouse_id
  from public.sales s
  join public.warehouses w
    on w.company_id = s.company_id
   and w.sales_rep_id = s.sales_rep_id
   and w.kind = 'rep_custody'
   and w.is_active is not false
  where s.sales_rep_id is not null
  group by s.id
) cw
where sm.warehouse_id is null
  and sm.created_at < (select ts from _cutoff)
  and sm.reference_type = 'sale'
  and sm.reference_id::text = cw.sale_id::text;

-- 5) الباك-فيل العام: الباقي → المخزن الرئيسي بتاع فرعها.
update public.stock_movements sm
set warehouse_id = mw.warehouse_id
from _main_wh mw
where sm.warehouse_id is null
  and sm.created_at < (select ts from _cutoff)
  and sm.company_id = mw.company_id
  and sm.branch_id = mw.branch_id;

-- 5) الفحوصات — أي واحدة تفشل بترجّع الـtransaction كلها.

-- 5a) الثابت: مفيش صف زاد أو نقص، ومجموع الكميات زي ما هو.
do $$
declare v_rows bigint; v_qty numeric; b_rows bigint; b_qty numeric;
begin
  select rows, qty into b_rows, b_qty from _sm_before;
  select count(*), coalesce(sum(quantity), 0) into v_rows, v_qty
  from public.stock_movements
  where created_at < (select ts from _cutoff);

  if v_rows <> b_rows then
    raise exception 'عدد الحركات اتغير: % → %', b_rows, v_rows;
  end if;
  if v_qty <> b_qty then
    raise exception 'مجموع الكميات اتغير: % → %', b_qty, v_qty;
  end if;
end $$;

-- 5b) مفيش حركة بفرع معروف ولسه من غير مخزن.
do $$
declare v_left bigint;
begin
  select count(*) into v_left
  from public.stock_movements
  where warehouse_id is null
    and branch_id is not null
    and created_at < (select ts from _cutoff);

  if v_left > 0 then
    raise exception 'لسه % حركة بفرع معروف من غير مخزن', v_left;
  end if;
end $$;

-- 5c) كل فرع عنده بضاعة بقى له مخزن رئيسي.
do $$
declare v_missing bigint;
begin
  select count(*) into v_missing
  from (select distinct company_id, branch_id from public.inventory_balances where branch_id is not null) b
  where not exists (
    select 1 from public.warehouses w
    where w.company_id = b.company_id and w.branch_id = b.branch_id
      and w.kind = 'main' and w.is_active is not false
  );

  if v_missing > 0 then
    raise exception 'فيه % فرع لسه من غير مخزن رئيسي', v_missing;
  end if;
end $$;

-- 6) تقارير للمراجعة (مش بتفشل):
-- 6a) حركات ملهاش فرع أصلاً — مش قابلة للنقل، لازم تتشاف يدوي.
select count(*) as movements_without_branch
from public.stock_movements
where branch_id is null
  and created_at < (select ts from _cutoff);

-- 6b) فروق مجموع المخازن مقابل رصيد الفرع.
select ib.company_id,
       ib.branch_id,
       sum(ib.quantity_on_hand)                                  as branch_qty,
       coalesce(wh.warehouse_qty, 0)                             as warehouse_qty,
       coalesce(wh.warehouse_qty, 0) - sum(ib.quantity_on_hand)   as diff
from public.inventory_balances ib
left join (
  select w.company_id, w.branch_id, sum(wb.quantity_on_hand) as warehouse_qty
  from public.warehouses w
  join public.warehouse_balances wb on wb.warehouse_id = w.id
  group by w.company_id, w.branch_id
) wh on wh.company_id = ib.company_id and wh.branch_id = ib.branch_id
group by ib.company_id, ib.branch_id, wh.warehouse_qty
having coalesce(wh.warehouse_qty, 0) - sum(ib.quantity_on_hand) <> 0
order by ib.company_id, ib.branch_id;

commit;
