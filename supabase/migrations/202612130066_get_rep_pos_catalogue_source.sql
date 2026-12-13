-- 202612130066_get_rep_pos_catalogue_source.sql
--
-- الهدف: التطبيق يعرف كتالوج البيع جاي من عهدة المندوب ولا من الفرع، عشان
-- لما العهدة تكون فاضية يقول «عهدتك فاضية — كلّم الإدارة» بدل شاشة فاضية.
--
-- ليه دالة تانية مش عمود في النتيجة؟
--   العمود بيركب على الصفوف، والصفوف مش موجودة أصلًا لما العهدة فاضية. يعني
--   الحالة اللي محتاجين نعرفها (عهدة موجودة وفاضية) هي بالظبط الحالة اللي
--   مفيش فيها صف يحمل العمود. عشان كده:
--     1. get_rep_pos_catalogue بترجّع عمود catalogue_source مع كل صف
--        ('custody' أو 'branch') — مفيد ومتوافق مع التطبيق الحالي لأنه بيقرا
--        المفاتيح اللي يعرفها بس.
--     2. rep_pos_catalogue_source بترجّع مصدر الكتالوج من غير صفوف، والتطبيق
--        بيناديها بس لما النتيجة تيجي فاضية.
--
-- اللي مش بيتغيّر: نفس الأعمدة ونفس الترتيب في get_rep_pos_catalogue،
-- والعمود الجديد آخر واحد. أي نسخة قديمة من التطبيق بتقرا زي ما هي.

begin;

-- تغيير نوع الإرجاع محتاج إعادة إنشاء الدالة، مش create or replace.
drop function if exists public.get_rep_pos_catalogue(uuid, uuid);

create function public.get_rep_pos_catalogue(
  p_company_id uuid,
  p_branch_id uuid
)
returns table (
  product_id uuid,
  product_name text,
  default_unit_id uuid,
  default_unit_name text,
  default_price numeric,
  min_price numeric,
  max_price numeric,
  barcode text,
  sku text,
  stock_qty numeric,
  extra_units jsonb,
  catalogue_source text
)
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_rep uuid;
  v_wh  uuid;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_rep := public.current_sales_rep_id(p_company_id);

  if v_rep is not null then
    select sr.warehouse_id into v_wh
      from public.sales_reps sr
     where sr.id = v_rep;
  end if;

  -- مندوب بلا عهدة (أو مستخدم مش مندوب): كتالوج الفرع زي ما هو.
  if v_wh is null then
    return query
      select c.product_id, c.product_name, c.default_unit_id, c.default_unit_name,
             c.default_price, c.min_price, c.max_price, c.barcode, c.sku,
             c.stock_qty, c.extra_units, 'branch'::text
        from public.get_pos_catalogue(p_company_id, p_branch_id) as c;
    return;
  end if;

  return query
    select
      p.id,
      p.name,
      p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price,
      p.max_selling_price,
      p.barcode,
      p.sku,
      wb.quantity_on_hand,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id,
          'unit_id', pu.unit_id,
          'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from public.product_units pu
        join public.units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb),
      'custody'::text
    from public.warehouse_balances wb
    join public.products p
      on p.id = wb.product_id
     and p.company_id = p_company_id
     and p.is_active = true
    left join public.units du on du.id = p.default_unit_id
    where wb.warehouse_id = v_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end;
$function$;

revoke all on function public.get_rep_pos_catalogue(uuid, uuid) from public, anon;
grant execute on function public.get_rep_pos_catalogue(uuid, uuid)
  to authenticated, service_role;

-- مصدر الكتالوج من غير صفوف: بيتنادى لما النتيجة تيجي فاضية.
create or replace function public.rep_pos_catalogue_source(p_company_id uuid)
returns text
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_rep uuid;
  v_wh  uuid;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_rep := public.current_sales_rep_id(p_company_id);

  if v_rep is not null then
    select sr.warehouse_id into v_wh
      from public.sales_reps sr
     where sr.id = v_rep;
  end if;

  if v_wh is null then
    return 'branch';
  end if;

  return 'custody';
end;
$function$;

revoke all on function public.rep_pos_catalogue_source(uuid) from public, anon;
grant execute on function public.rep_pos_catalogue_source(uuid)
  to authenticated, service_role;

commit;
