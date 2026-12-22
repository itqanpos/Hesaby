-- ============================================================================
-- Migration : 202612222900_stock_movements_fill_warehouse_rep_custody_source.sql
-- Purpose   : مخزن حركة بيع المندوب يتحدد من `sales_reps.warehouse_id` (عهدته)،
--             مش من العمود القديم `warehouses.sales_rep_id` — ومن غير إسقاط
--             صامت على المخزن الرئيسي لما العهدة مش متظبطة.
--
-- البلاغ (محمد، 2026-12-21): مندوب في التطبيق الرئيسي بيبيع من المخزن الرئيسي
-- بدل عهدته، فالمخزون والعهدة بيبقوا غلط.
--
-- التشخيص (كود + بيانات الحي):
--   * التطبيق الرئيسي ما بيبعتش مخزن ولا مندوب مع البيع (`create_sale_draft`)،
--     فالمخزن بيتحدد في التريجر BEFORE `stock_movements_fill_warehouse`.
--   * التريجر كان بيدوّر على مخزن العهدة من `warehouses.sales_rep_id` بس — عمود
--     قديم مربوط بالمخزن، مش بـ`sales_reps.warehouse_id` اللي شاشات العهدة
--     بتكتب فيه. لو الربط ده ناقص (أو المخزن لسه ما اتعملش) كان بيسقط في صمت
--     على المخزن الافتراضي للفرع، من غير أي رسالة.
--   * دليل حقيقي: INV-2026-0165 (شركة محمد، 2026-12-20 15:02 UTC، مندوب علي،
--     21 سطر، 1450.00) — كل الـ21 حركة على «المخزن الرئيسي». ومخزن عهدة علي
--     اتعمل 17:04 UTC، أي بعد الفاتورة بساعتين. المندوب نفسه متسجل من 12-19.
--
-- التغيير (دالة واحدة: صفر DDL، صفر كتابة بيانات، صفر تغيير صلاحيات):
--   1. المصدر الأول: `sales_reps.warehouse_id` بشرط مخزن `rep_custody` ونشط.
--   2. `warehouses.sales_rep_id` بقى fallback للصفوف القديمة بنفس الشروط.
--   3. مندوب `rep_type = 'custody'` ومفيش له مخزن عهدة سليم = استثناء واضح
--      (check_violation) بدل الإسقاط الصامت على الرئيسي.
--   4. نفس المسار للمرتجع (`sale_return`): الدالة بتقرا `sale_returns.sales_rep_id`
--      كمان، فالمرتجع بيروح مخزن العهدة زي البيع.
--
-- اللي ما اتغيّرش: مالك/أدمن/مدير بيسيبوا مسار الفرع (قرار محمد 2026-12-15)،
-- والمندوب اللي نوعه `no_custody` بيبيع من مخزن الفرع زي ما هو.
--
-- التراجع: supabase/rollbacks/ROLLBACK_2900_stock_movements_fill_warehouse.sql
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.stock_movements_fill_warehouse()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sales_rep uuid;
  v_doc_wh    uuid;
  v_rep_wh    uuid;
  v_rep_type  text;
  v_wh_ok     uuid;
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

  -- (1) و (2) و (3): بيع أو مرتجع بيع لمندوب.
  if new.reference_type in ('sale', 'sale_return') and new.reference_id is not null then
    if new.reference_type = 'sale' then
      select s.sales_rep_id into v_sales_rep
        from public.sales s where s.id = new.reference_id limit 1;
    else
      select r.sales_rep_id into v_sales_rep
        from public.sale_returns r where r.id = new.reference_id limit 1;
    end if;

    if v_sales_rep is not null then
      select sr.warehouse_id, sr.rep_type
        into v_rep_wh, v_rep_type
        from public.sales_reps sr
       where sr.id = v_sales_rep
         and sr.company_id = new.company_id;

      -- (1) المصدر الأول: sales_reps.warehouse_id — بشرط إنه مخزن عهدة سليم.
      if v_rep_wh is not null then
        select w.id into v_wh_ok
          from public.warehouses w
         where w.id = v_rep_wh
           and w.company_id = new.company_id
           and w.kind = 'rep_custody'
           and w.is_active is not false;
        if v_wh_ok is not null then
          new.warehouse_id := v_wh_ok;
          return new;
        end if;
      end if;

      -- (2) fallback للصفوف القديمة: warehouses.sales_rep_id — بنفس الشروط.
      select w.id into v_wh_ok
        from public.warehouses w
       where w.company_id = new.company_id
         and w.sales_rep_id = v_sales_rep
         and w.kind = 'rep_custody'
         and w.is_active is not false
       order by w.id
       limit 1;
      if v_wh_ok is not null then
        new.warehouse_id := v_wh_ok;
        return new;
      end if;

      -- (3) مندوب عهدة ومفيش مخزن عهدة سليم: استثناء واضح، مش إسقاط صامت على الرئيسي.
      --     بيع بس؛ مرتجع المندوب بيكمّل للمخزن الافتراضي زي ما كان.
      if v_rep_type = 'custody' then
        raise exception 'مخزن العهدة للمندوب مش متظبط — كلّم الإدارة.'
          using errcode = 'check_violation';
      end if;
    end if;
  end if;

  -- (4) الافتراضي: المخزن المعلّم افتراضي للفرع، وإلا الأقدم.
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
$function$;

commit;
