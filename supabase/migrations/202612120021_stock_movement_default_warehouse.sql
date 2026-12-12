-- 202612120021_stock_movement_default_warehouse.sql
--
-- بعد باك-فيل 202612120020 كل الحركات القديمة بقت على مخزن. المشكلة إن أي
-- حركة جديدة بتتكتب من التريجرات (apply_sale_status_change، المشتريات،
-- المرتجعات، الجرد) مش بتحط warehouse_id، فبترجع NULL من أول بيعة جديدة.
--
-- الحل: تريجر واحد على stock_movements بيملا warehouse_id لو جاي NULL:
--   1. بيع مندوب (الفاتورة sales_rep_id مش NULL) → مخزن العهدة بتاع المندوب.
--   2. غير كده → المخزن الرئيسي بتاع الفرع.
--   3. لو مفيش أي واحد منهم → بيسيبها NULL (مش بيفشل الكتابة: بيع متسجل
--      بلا مخزن أهون من بيع ضايع، والباك-فيل بيتعالج بعدها).
--
-- مفيش أي تغيير على الكميات ولا على الأرصدة — بس تعيين warehouse_id.

create or replace function public.stock_movements_fill_warehouse()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sales_rep uuid;
begin
  if new.warehouse_id is not null or new.branch_id is null then
    return new;
  end if;

  -- بيع مرتبط بمندوب؟
  if new.reference_type = 'sale' and new.reference_id is not null then
    select s.sales_rep_id into v_sales_rep
    from public.sales s
    where s.id = new.reference_id
    limit 1;

    if v_sales_rep is not null then
      select w.id into new.warehouse_id
      from public.warehouses w
      where w.company_id = new.company_id
        and w.sales_rep_id = v_sales_rep
        and w.kind = 'rep_custody'
        and w.is_active is not false
      order by w.id
      limit 1;

      if new.warehouse_id is not null then
        return new;
      end if;
    end if;
  end if;

  -- المخزن الرئيسي بتاع الفرع (الأقدم created_at، وبعدها الأقل id).
  select w.id into new.warehouse_id
  from public.warehouses w
  where w.company_id = new.company_id
    and w.branch_id = new.branch_id
    and w.kind = 'main'
    and w.is_active is not false
  order by w.created_at nulls last, w.id
  limit 1;

  return new;
end;
$$;

drop trigger if exists stock_movements_fill_warehouse on public.stock_movements;
drop trigger if exists aa_stock_movements_fill_warehouse on public.stock_movements;
-- الاسم مقصود يبدأ بـ aa: ترتيب تريجرات BEFORE INSERT أبجدي بالاسم، فلازم
-- يشتغل قبل apply_stock_movement (اللي بيخصم من الرصيد وبيتخطى العهدة).
create trigger aa_stock_movements_fill_warehouse
  before insert on public.stock_movements
  for each row execute function public.stock_movements_fill_warehouse();
