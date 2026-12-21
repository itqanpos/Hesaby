-- ============================================================================
-- Migration : 202612211630_rep_sale_requires_active_custody.sql
-- Purpose   : مندوب نوعه «عهدة» ولسه ماتفعّلش ما يبيعش من مخزون الشركة بالصمت.
--
-- المشكلة: `sales_fill_rep_id` (من 202612211300) بترجع مسار الفرع لما
-- `sales_reps.warehouse_id` يكون NULL. النتيجة: مندوب عهدة لسه ماتفعّلش يقدر
-- يبيع، والبضاعة تخرج من مخزن الفرع والكاش يدخل درج الفرع، وعهدته تفضل صفر —
-- من غير أي رسالة. ده نفس التسريب اللي الميجريشن اللي قبله بيوصفه.
--
-- الحل: نفس الدالة بالحرف، بس لو المستخدم:
--   • مش owner/admin/manager، و
--   • عنده سجل مندوب **نشط** و `rep_type = 'custody'`، و
--   • مفيش مخزن متسجل (`warehouse_id is null`)
-- → `raise exception 'CUSTODY_NOT_ACTIVE: …'` برسالة عربية واضحة بدل ما
-- تروح البيعة على الفرع. التطبيق بيعرض نص السيرفر زي ما هو (باتش رسايل
-- الأخطاء)، فالرسالة دي بتوصل للمستخدم من غير أي تعديل في فلاتر.
--
-- ونفس المنع لما يكون فيه مخزن متسجل بس نوعه مش `rep_custody` (فيه صف قديم
-- كده في الإنتاج) — برسالة مختلفة تقول إن المشكلة في ربط المخزن. **تحذير:**
-- الحساب ده هيتوقف عن البيع لحد ما مخزنه يتصلح؛ لو ده مش مطلوب، ارجع للنسخة
-- اللي بترفع بس لما `warehouse_id` فاضي (سطر واحد).
--
-- مفيش تغيير schema. آمنة تتشغل أكتر من مرة.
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

  if v_rep_id is null or v_rep_type <> 'custody' then
    return new;
  end if;

  -- مندوب عهدة من غير مخزن عهدة = عهدته لسه ماتفعلتش. ممنوع يبيع من مخزون
  -- الشركة بالصمت؛ لازم يفعّل العهدة الأول.
  if v_rep_wh is null then
    raise exception 'CUSTODY_NOT_ACTIVE: عهدة المندوب لسه ماتفعلتش — فعّل العهدة الأول قبل ما تبيع.'
      using errcode = '42501';
  end if;

  select w.kind into v_wh_kind
    from public.warehouses w
   where w.id = v_rep_wh;

  -- مخزن متسجل بس مش مخزن عهدة (حالة بيانات قديمة): نفس المنع، برسالة توضح
  -- إن المشكلة في ربط المخزن مش في التفعيل.
  if v_wh_kind is distinct from 'rep_custody' then
    raise exception 'CUSTODY_NOT_ACTIVE: مخزن المندوب مش مخزن عهدة — فعّل العهدة من شاشة العهدة.'
      using errcode = '42501';
  end if;

  new.sales_rep_id := v_rep_id;
  return new;
end;
$function$;

comment on function public.sales_fill_rep_id() is
  'بيملا sales_rep_id: تطبيق المندوب بالـGUC، والتطبيق الرئيسي لمندوب عهدة '
  'حقيقي بس (دور مش owner/admin/manager + rep_type=custody + مخزن rep_custody). '
  'مندوب عهدة من غير مخزن يتفعل بيرفض البيع برسالة CUSTODY_NOT_ACTIVE.';
