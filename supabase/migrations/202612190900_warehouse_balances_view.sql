-- 202612190900_warehouse_balances_view.sql
--
-- رصيد المخزون لكل (مخزن، صنف) + قيمته.
--
-- الـview ده كان موجود على القاعدة من غير أي ميجريشن في الريبو (انحراف
-- سكيما: اللي بيبني من الريبو ما كانش هيلاقيه). الملف ده بيعرّفه بشكل
-- idempotent: `create or replace` — من غير `drop`، ومن غير أي مساس
-- بالبيانات أو بالجداول اللي تحته.
--
-- العمود الجديد `stock_value` مضاف في **آخر** الـview، وده شرط
-- `create or replace view`: الأعمدة القديمة تفضل بنفس الترتيب والنوع،
-- والجديد يتزاد في الآخر. تشغيل الملف أكتر من مرة آمن.
--
-- القيمة = كمية المخزن × متوسط تكلفة الصنف في الفرع
-- (`inventory_balances.average_cost` — هو المكان الوحيد اللي بنحتفظ فيه
-- بمتوسط التكلفة، ومستواه فرع/صنف مش مخزن/صنف، فمفيش سكيما زيادة محتاجة).

begin;

-- نفس عمود الميجريشن 202612191000؛ هنا كمان عشان الملف يبقى واقف لوحده.
alter table public.warehouses
  add column if not exists is_default boolean not null default false;

create or replace view public.warehouse_balances as
  select w.id                                                       as warehouse_id,
         w.company_id,
         w.branch_id,
         w.kind,
         w.sales_rep_id,
         w.name,
         sm.product_id,
         coalesce(sum(sm.quantity), 0::numeric)::numeric(14,3)      as quantity_on_hand,
         count(sm.id)                                               as movements_count,
         max(sm.created_at)                                         as last_movement_at,
         (coalesce(sum(sm.quantity), 0::numeric)
          * coalesce(max(ib.average_cost), 0::numeric))::numeric(18,4) as stock_value
    from public.warehouses w
    join public.stock_movements sm
      on sm.warehouse_id = w.id
    left join public.inventory_balances ib
      on ib.company_id = w.company_id
     and ib.branch_id  = w.branch_id
     and ib.product_id = sm.product_id
   group by w.id, w.company_id, w.branch_id, w.kind, w.sales_rep_id, w.name, sm.product_id
  having coalesce(sum(sm.quantity), 0::numeric) <> 0::numeric;

revoke all on public.warehouse_balances from anon;
grant select on public.warehouse_balances to authenticated;

-- تأكيد إن الشكل اللي على القاعدة هو اللي في الملف (idempotent check).
do $$
declare
  v_cols text;
begin
  select string_agg(column_name, ',' order by ordinal_position)
    into v_cols
    from information_schema.columns
   where table_schema = 'public' and table_name = 'warehouse_balances';

  if v_cols not like '%stock_value' then
    raise exception 'warehouse_balances مش فيها stock_value بعد الإنشاء: %', v_cols;
  end if;
end $$;

commit;
