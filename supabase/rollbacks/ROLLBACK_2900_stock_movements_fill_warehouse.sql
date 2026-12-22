-- ============================================================================
-- Rollback : ROLLBACK_2900_stock_movements_fill_warehouse.sql
-- Purpose  : يرجّع `stock_movements_fill_warehouse` لجسمها اللي في
--            202612191000 (اللي على الحي قبل الإصلاح) بالحرف.
--            مفيش أي داتا بتتغير: دالة بس.
--
--            **تحذير:** الرجوع بيرجّع البلاغ: مخزن حركة بيع المندوب يرجع يتحدد
--            من `warehouses.sales_rep_id`، وبيسقط في صمت على المخزن الرئيسي لو
--            العهدة مش متظبطة.
-- ============================================================================

begin;

create or replace function public.stock_movements_fill_warehouse()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sales_rep uuid;
  v_doc_wh    uuid;
begin
  if new.warehouse_id is not null or new.branch_id is null then
    return new;
  end if;

  -- (0) مخزن المستند: الفاتورة/الجرد اللي الحركة طالعة منه.
  if new.reference_type is not null and new.reference_id is not null then
    if new.reference_type = 'sale' then
      select s.warehouse_id into v_doc_wh
        from public.sales s where s.id = new.reference_id limit 1;
    elsif new.reference_type = 'purchase' then
      select p.warehouse_id into v_doc_wh
        from public.purchases p where p.id = new.reference_id limit 1;
    elsif new.reference_type = 'sale_return' then
      select r.warehouse_id into v_doc_wh
        from public.sale_returns r where r.id = new.reference_id limit 1;
    elsif new.reference_type = 'stock_count' then
      select c.warehouse_id into v_doc_wh
        from public.stock_count_sessions c where c.id = new.reference_id limit 1;
    end if;

    if v_doc_wh is not null then
      new.warehouse_id := v_doc_wh;
      return new;
    end if;
  end if;

  -- (1) بيع مندوب: مخزن العهدة بتاعه.
  if new.reference_type = 'sale' and new.reference_id is not null then
    select s.sales_rep_id into v_sales_rep
      from public.sales s where s.id = new.reference_id limit 1;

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

  -- (2) الافتراضي: المخزن المعلّم افتراضي للفرع، وإلا الأقدم (سلوك ما قبل 20261219).
  select w.id into new.warehouse_id
    from public.warehouses w
   where w.company_id = new.company_id
     and w.branch_id  = new.branch_id
     and w.kind       = 'main'
     and w.is_active is not false
   order by w.is_default desc, w.created_at nulls last, w.id
   limit 1;

  return new;
end;
$$;

commit;
