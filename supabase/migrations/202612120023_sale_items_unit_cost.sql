-- 202612120023_sale_items_unit_cost.sql
--
-- الخطوة الأولى من تثبيت التكلفة: عمود تكلفة الوحدة على سطر البيع نفسه.
-- النهارده التقارير بتقرا التكلفة من stock_movements.unit_cost، فأي تعديل في
-- متوسط التكلفة أو حذف حركة بيغيّر تقارير قديمة. العمود ده بيثبّت التكلفة
-- وقت البيع.
--
-- الملف ده **إضافي وآمن**: بيضيف العمود وبيملاه للصفوف القديمة من الحركات
-- الموجودة. مفيش أي تغيير في أي دالة هنا، ولا في أي مبلغ.
--
-- الخطوة اللي بعده (ملف منفصل، مستني نص production من apply_sale_status_change):
-- الدالة تكتب unit_cost وقت التأكيد من
--   coalesce(nullif(ib.average_cost, 0), p.cost_price, 0)
-- وتستخدمه هي نفسها في stock_movements.unit_cost بدل unit_price.

begin;

alter table public.sale_items
  add column if not exists unit_cost numeric(15,4);

comment on column public.sale_items.unit_cost is
  'تكلفة الوحدة وقت البيع (متوسط التكلفة في الفرع، وإلا cost_price للصنف). '
  'بتتثبّت وقت تأكيد الفاتورة عشان التقارير ما تتغيّرش لما التكلفة تتعدّل.';

-- ملء الصفوف القديمة من حركة sale_out بتاعة نفس الفاتورة ونفس الصنف.
-- بناخد حركة واحدة لكل (فاتورة، صنف) — لو فيه أكتر، الأقدم.
update public.sale_items i
set unit_cost = m.unit_cost
from (
  select distinct on (x.reference_id, x.product_id)
         x.reference_id, x.product_id, x.unit_cost
    from public.stock_movements x
   where x.reference_type = 'sale'
     and x.movement_type = 'sale_out'
     and x.unit_cost is not null
   order by x.reference_id, x.product_id, x.created_at
) m
where i.unit_cost is null
  and i.sale_id::text = m.reference_id::text
  and i.product_id = m.product_id;

-- تقرير بعد الملء (للمراجعة، مش بيفشل):
select count(*) filter (where unit_cost is null)      as rows_without_cost,
       count(*)                                      as rows_total
from public.sale_items;

commit;
