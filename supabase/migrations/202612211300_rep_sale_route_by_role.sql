-- ============================================================================
-- Migration : 202612211300_rep_sale_route_by_role.sql
-- Purpose   : مبيعات المندوب من التطبيق الرئيسي تتخصم من عهدته — بالقاعدة الصح.
--
-- المشكلة: `sales_rep_id` كان بيتكتب بس لما `hesaby.rep_sale = 'on'`، والإعداد
-- ده بيتحطه تطبيق المندوب لوحده. فمندوب حقيقي بيدخل تطبيق حسابي كان بيبيع من
-- مخزن الفرع: `apply_sale_status_change` بتكتب حركة `sale_out` بـ`branch_id`
-- من غير `warehouse_id`، و`apply_stock_movement` بتوجّه الحركة لمخزن العهدة
-- **بس** لو الفاتورة عليها `sales_rep_id`. النتيجة: البضاعة تخرج من مخزون
-- الشركة والعهدة تفضل زي ما هي، ومحدش بياخد خطأ.
--
-- والسبب في القيد القديم حقيقي: مالك/أدمن مسجّل مندوب عهدة (زي حساب محمد في
-- 15 ديسمبر) كان بيبيع من عهدة فاضية فتفشل الفاتورة.
--
-- القاعدة الجديدة (اتأكدت من محمد 2026-12-21):
--   • مسار الفرع: الدور owner / admin / manager — أو مفيش سجل مندوب عهدة —
--     أو المخزن مش `kind = 'rep_custody'`.
--   • مسار العهدة: دور تاني (زي cashier) + سجل مندوب نشط `rep_type='custody'`
--     + مخزنه `kind='rep_custody'`.
--   • تطبيق المندوب زي ما هو: الـGUC `hesaby.rep_sale='on'` لسه بيملا
--     `sales_rep_id` قبل أي حاجة.
--
-- مفيش تغيير schema: نفس الدالة، نفس التريجر (BEFORE INSERT على `sales`)،
-- نفس العمود. اللي اتغير هو شرط ملى `sales_rep_id`.
--
-- ملاحظة على الداتا الحالية: فيه صف مندوب `rep_type='custody'` ومخزنه
-- `kind='main'` — عشان كده الشرط بيفحص `warehouses.kind` مش `rep_type` لوحده.
--
-- آمنة للتشغيل أكتر من مرة: `create or replace` على دالة بس.
-- ============================================================================

create or replace function public.sales_fill_rep_id()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_role     text;
  v_rep_id   uuid;
  v_rep_type text;
  v_rep_wh   uuid;
  v_wh_kind  text;
begin
  if new.sales_rep_id is not null then
    return new;
  end if;

  -- 1. تطبيق المندوب: زي ما هو بالحرف.
  if coalesce(current_setting('hesaby.rep_sale', true), 'off') = 'on' then
    new.sales_rep_id := public.current_sales_rep_id(new.company_id);
    return new;
  end if;

  -- 2. التطبيق الرئيسي: مندوب عهدة حقيقي بس.
  select cm.role into v_role
    from public.company_members cm
   where cm.company_id = new.company_id
     and cm.user_id = auth.uid()
   limit 1;

  -- مالك/أدمن/مدير بيسيبوا مسار الفرع حتى لو عندهم سجل مندوب.
  if v_role is null or v_role in ('owner', 'admin', 'manager') then
    return new;
  end if;

  select sr.id, sr.rep_type, sr.warehouse_id
    into v_rep_id, v_rep_type, v_rep_wh
    from public.sales_reps sr
   where sr.company_id = new.company_id
     and sr.user_id = auth.uid()
     and sr.is_active = true
   limit 1;

  if v_rep_id is null
     or v_rep_type <> 'custody'
     or v_rep_wh is null then
    return new;
  end if;

  select w.kind into v_wh_kind
    from public.warehouses w
   where w.id = v_rep_wh;

  if v_wh_kind is distinct from 'rep_custody' then
    return new;
  end if;

  new.sales_rep_id := v_rep_id;
  return new;
end;
$function$;

comment on function public.sales_fill_rep_id() is
  'بيملا sales_rep_id: تطبيق المندوب بالـGUC، والتطبيق الرئيسي لمندوب عهدة '
  'حقيقي بس (دور مش owner/admin/manager + rep_type=custody + مخزن rep_custody).';
