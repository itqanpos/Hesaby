-- ============================================================================
-- Migration : 202612161040_rep_pos_catalogue_live_definition.sql
-- Purpose   : توثيق التعريف **الحي** لـget_rep_pos_catalogue وrep_pos_catalogue_source
--             في المكان الصح (Hesaby/supabase/migrations).
--
--   الخلفية: الدالتين دول اتعملوا في ريبو المندوب
--   (hesabi_sales_rep/supabase/migrations/07_rep_pos_catalogue_no_custody.sql)،
--   وفي Hesaby فيه ميجريشنات أقدم (202612130062 و202612130066) بتعرّف نفس
--   الأسماء بجسم **مختلف**. فحص اللايف بالـmd5 (شيل المسافات من جسم الدالة)
--   أثبت إن الشغال هو نسخة ريبو المندوب:
--     get_rep_pos_catalogue  → 0ac3da3ac566fac4656861bbc8be73e1
--     rep_pos_catalogue_source → 54472018d86d60119d3c6bcccf8f1884
--   ونسخ Hesaby القديمة (1c61c7c2… / 64054527… / b62f0c99…) مش شغالة.
--
--   الملف ده بينقل التعريف الشغال زي ما هو بالحرف، عشان اللايف يبقى له مصدر
--   واحد مؤرّخ. لو اتنفّذ على قاعدة مطابقة، النتيجة نفس التعريف (الـmd5 ما
--   بيتغيّرش) — فهو توثيق، مش تغيير سلوك. الميجريشنات القديمة (130062/130066)
--   مابتتشالش من التاريخ؛ دي بس اللي بقت المصدر.
--
-- آمنة تتكرر.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) كتالوج البيع: عهدة المندوب أو مخزن الفرع
-- ---------------------------------------------------------------------------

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
  v_kind text;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select sr.id, sr.warehouse_id
    into v_rep, v_wh
    from public.sales_reps sr
   where sr.id = public.current_sales_rep_id(p_company_id);

  -- نفس قاعدة stock_movements_fill_warehouse: لو sales_reps.warehouse_id
  -- فاضي، مخزن العهدة هو اللي مربوط بالمندوب في warehouses.
  if v_rep is not null and v_wh is null then
    select w.id into v_wh
      from public.warehouses w
     where w.company_id = p_company_id
       and w.sales_rep_id = v_rep
       and w.kind = 'rep_custody'
       and w.is_active is not false
     order by w.id
     limit 1;
  end if;

  -- ونفس قاعدة apply_stock_movement: الحركة بتتعامل معاملة العهدة بس لو
  -- المخزن نفسه kind = 'rep_custody'. أي مخزن تاني = مخزون الفرع.
  if v_wh is not null then
    select w.kind into v_kind from public.warehouses w where w.id = v_wh;
  end if;

  -- مندوب بلا عهدة (أو مستخدم مش مندوب): كتالوج مخزن الفرع، بمصدر واضح.
  if v_wh is null or v_kind is distinct from 'rep_custody' then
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

-- ---------------------------------------------------------------------------
-- 2) مصدر الكتالوج من غير صفوف
-- ---------------------------------------------------------------------------
-- التطبيق بيناديها لما الكتالوج ييجي فاضي (مفيش صف يحمل العمود)، عشان يفرّق
-- بين «عهدتك فاضية» و«مخزن الفرع فاضي» و«مفيش أصناف».

create or replace function public.rep_pos_catalogue_source(p_company_id uuid)
returns text
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_rep  uuid;
  v_wh   uuid;
  v_kind text;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select sr.id, sr.warehouse_id
    into v_rep, v_wh
    from public.sales_reps sr
   where sr.id = public.current_sales_rep_id(p_company_id);

  if v_rep is not null and v_wh is null then
    select w.id into v_wh
      from public.warehouses w
     where w.company_id = p_company_id
       and w.sales_rep_id = v_rep
       and w.kind = 'rep_custody'
       and w.is_active is not false
     order by w.id
     limit 1;
  end if;

  if v_wh is not null then
    select w.kind into v_kind from public.warehouses w where w.id = v_wh;
  end if;

  if v_wh is null or v_kind is distinct from 'rep_custody' then
    return 'branch';
  end if;

  return 'custody';
end;
$function$;

revoke all on function public.rep_pos_catalogue_source(uuid) from public, anon;
grant execute on function public.rep_pos_catalogue_source(uuid)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3) تحقق
-- ---------------------------------------------------------------------------

do $$
declare
  v_n int;
begin
  -- الدالتين موجودتين بنفس التوقيع.
  select count(*) into v_n
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('get_rep_pos_catalogue', 'rep_pos_catalogue_source');
  if v_n <> 2 then
    raise exception 'expected 2 catalogue functions, found %', v_n;
  end if;

  -- عمود catalogue_source لسه آخر عمود في الإرجاع (التطبيق بيقراه بالاسم،
  -- بس الترتيب بيفضل زي ما هو عشان أي نسخة قديمة).
  select count(*) into v_n
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname = 'get_rep_pos_catalogue'
     and p.proargnames[array_length(p.proargnames, 1)] = 'catalogue_source';
  if v_n <> 1 then
    raise exception 'catalogue_source is not the last returned column';
  end if;

  -- الصلاحيات: authenticated + service_role بس، مفيش anon.
  if has_function_privilege('anon', 'public.get_rep_pos_catalogue(uuid,uuid)', 'execute') then
    raise exception 'anon can execute get_rep_pos_catalogue';
  end if;
  if not has_function_privilege('authenticated', 'public.get_rep_pos_catalogue(uuid,uuid)', 'execute') then
    raise exception 'authenticated cannot execute get_rep_pos_catalogue';
  end if;

  raise notice 'rep pos catalogue ready: custody for reps with a custody warehouse, branch otherwise';
end $$;

notify pgrst, 'reload schema';

commit;
