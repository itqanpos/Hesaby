-- ============================================================================
-- Migration : 202612150131_rep_sale_flag_for_rep_attribution.sql
-- Purpose   : فاتورة البيع من التطبيق الرئيسي كانت بتتسجل باسم المندوب لو اللي
--             بيعملها عنده صف في `sales_reps` — حتى لو هو owner بيبيع من
--             التطبيق الرئيسي. وبعد كده `apply_stock_movement` بيحوّل حركة
--             المخزون لمخزن عهدته، والشاشة أصلاً بتعرض مخزون الفرع
--             (`get_pos_catalogue` بيقرا `inventory_balances`) → البيعة بتترفض
--             بـ«Insufficient custody stock» على أي صنف مش في عهدته.
--
--             الحالة اللي كشفتها: محمد (owner) عنده صف مندوب `6b286a09` في
--             شركة محمد. 8 مسودات بيع من التطبيق الرئيسي (869.96) كلها اتسجلت
--             بـ`sales_rep_id = 6b286a09`، ومخزن عهدته فيه صنف واحد مش من
--             السلة → كل تأكيد اترفض 23514، والتطبيق عرض «تعذّر إتمام البيع».
--
--             الحل: `aa_sales_fill_rep_id` (من 065) يملأ `sales_rep_id` لبيوع
--             **تطبيق المندوب** بس. `create_rep_sale` (المسار الوحيد لتطبيق
--             المندوب) بيظبط علم معاملة `hesaby.rep_sale = 'on'`، والتريجر
--             بيملأ لما العلم شغال. البيعة من `create_sale_draft` (التطبيق
--             الرئيسي) ما بتظبطش العلم → `sales_rep_id` يفضل null → الحركة على
--             مخزن الفرع زي ما الشاشة بتعرض.
--
--             ليه علم جلسة مش شرط على النوع؟ لأن `create_offline_sale` نفسها
--             مشتركة (التطبيق الرئيسي بيستخدمها في وضع الأوفلاين)، فمش ينفع
--             نستدل باسم الدالة. العلم معاملة-محلي (`set_config(..., true)`)
--             وبيتظبط جوه دالة security definer، فمش بيتسرب لبرّه ومش بيتأثر
--             بأي عميل.
--
--             مفيش أي تعديل على صفوف موجودة. آمنة تتكرر.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1) التريجر: بيملأ sales_rep_id لبيوع تطبيق المندوب بس
-- ----------------------------------------------------------------------------
create or replace function public.sales_fill_rep_id()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.sales_rep_id is null
     and coalesce(current_setting('hesaby.rep_sale', true), 'off') = 'on' then
    new.sales_rep_id := public.current_sales_rep_id(new.company_id);
  end if;
  return new;
end;
$function$;

-- ----------------------------------------------------------------------------
-- 2) create_rep_sale: بيعلّم المعاملة إنها بيعة مندوب قبل ما ينادي
--    create_offline_sale. باقي الجسم زي الإنتاج بالحرف.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_rep_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_rep_id uuid; v_rep_branch uuid; v_rep_active boolean; v_sale_id uuid; v_payload jsonb := p_payload;
begin
  select sr.id, sr.branch_id, sr.is_active into v_rep_id, v_rep_branch, v_rep_active
  from public.sales_reps sr where sr.company_id = p_company_id and sr.user_id = auth.uid() limit 1;

  if v_rep_id is null or v_rep_active is distinct from true then
    raise exception 'PERMISSION_DENIED: حساب مندوب غير صالح' using errcode = '42501';
  end if;

  if (v_payload->>'branch_id') is null or (v_payload->>'branch_id') = '' then
    v_payload := jsonb_set(v_payload, '{branch_id}', to_jsonb(v_rep_branch::text));
  end if;

  v_payload := jsonb_set(v_payload, '{sales_rep_id}', to_jsonb(v_rep_id::text));

  -- بيعة مندوب: التريجر aa_sales_fill_rep_id يكتب sales_rep_id، وحركة المخزون
  -- تروح مخزن العهدة.
  perform set_config('hesaby.rep_sale', 'on', true);

  v_sale_id := public.create_offline_sale(p_company_id, p_client_uuid, v_payload);

  update public.sales set sales_rep_id = v_rep_id where id = v_sale_id and sales_rep_id is null;
  return v_sale_id;
end $function$;

-- ----------------------------------------------------------------------------
-- 3) تحقق: الدالتين فعلاً بالشكل الجديد
-- ----------------------------------------------------------------------------
do $$
declare
  v_fill text;
  v_rep  text;
begin
  select pg_get_functiondef(p.oid) into v_fill
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'sales_fill_rep_id';
  if v_fill is null or position('hesaby.rep_sale' in v_fill) = 0 then
    raise exception 'sales_fill_rep_id لسه بتملأ sales_rep_id من غير العلم';
  end if;

  select pg_get_functiondef(p.oid) into v_rep
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'create_rep_sale';
  if v_rep is null or position('set_config(''hesaby.rep_sale''' in v_rep) = 0 then
    raise exception 'create_rep_sale مش بيظبط علم hesaby.rep_sale';
  end if;

  raise notice 'rep sale flag ready';
end $$;

commit;
