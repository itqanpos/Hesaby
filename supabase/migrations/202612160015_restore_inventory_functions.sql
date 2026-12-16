-- ============================================================================
-- 202612160015_restore_inventory_functions.sql
--
-- بند (10) — تصدير دوال `public` الموجودة على الإنتاج ومش في `supabase/migrations`.
-- المجموعة: المخزون والمخازن والوحدات
-- عدد الدوال: 8
--
-- المصدر: تفريغ `pg_get_functiondef` الحي (16 ديسمبر 2026) — منقول بايت ببايت.
-- الترتيب داخل الملف: الدوال اللي بتتنادى من دالة تانية بتتأخر عن اللي بتناديها
-- (مهم لدوال `LANGUAGE sql` لأن Postgres بيتحقق من جسمها وقت الإنشاء).
--
-- الصلاحيات: مسحوبة من public و anon، وممنوحة لـauthenticated و service_role.
-- أي دالة محتاجة anon لازم تتسجّل في whitelist 075 صراحةً.
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;

-- apply_stock_delta(uuid, text, numeric, text, uuid, text, text, text)
CREATE OR REPLACE FUNCTION public.apply_stock_delta(p_product_id uuid, p_unit_name text, p_delta numeric, p_reason text, p_reference_id uuid DEFAULT NULL::uuid, p_reference_type text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_device_id text DEFAULT NULL::text)
 RETURNS TABLE(unit_id uuid, stock_before numeric, stock_after numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_base RECORD;
    v_sold RECORD;
    v_factor NUMERIC;
    v_delta_base NUMERIC;
    v_before NUMERIC;
    v_after NUMERIC;
    v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    IF p_reason IN ('correction','adjustment','inventory') AND NOT is_my_admin() THEN
        RAISE EXCEPTION 'Only admins can perform % operations', p_reason USING errcode='P0003';
    END IF;

    SELECT id, factor, unit_name, is_base INTO v_sold
      FROM product_units
     WHERE product_id = p_product_id
       AND unit_name = p_unit_name
       AND tenant_id = v_tenant;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unit not found: % / %', p_product_id, p_unit_name USING errcode='P0001';
    END IF;

    v_factor := CASE WHEN v_sold.is_base THEN 1 ELSE COALESCE(v_sold.factor, 1) END;
    v_delta_base := p_delta * v_factor;

    SELECT id, stock INTO v_base
      FROM product_units
     WHERE product_id = p_product_id AND is_base = TRUE AND tenant_id = v_tenant
     FOR UPDATE;

    IF NOT FOUND THEN
        SELECT id, stock INTO v_base
          FROM product_units
         WHERE product_id = p_product_id AND tenant_id = v_tenant
         ORDER BY created_at LIMIT 1
         FOR UPDATE;
    END IF;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No units for product %', p_product_id USING errcode='P0001';
    END IF;

    v_before := COALESCE(v_base.stock, 0);
    v_after  := v_before + v_delta_base;

    IF v_after < 0 THEN
        RAISE EXCEPTION 'Insufficient stock for % (%): have %, need %',
            p_product_id, p_unit_name, v_before, ABS(v_delta_base)
            USING errcode='P0002';
    END IF;

    UPDATE product_units
       SET stock = v_after, updated_at = NOW()
     WHERE id = v_base.id;

    INSERT INTO stock_movements (
        tenant_id, product_id, unit_id, unit_name,
        delta, stock_before, stock_after,
        reason, reference_type, reference_id,
        user_id, device_id, notes
    ) VALUES (
        v_tenant, p_product_id, v_sold.id, p_unit_name,
        v_delta_base, v_before, v_after,
        p_reason, p_reference_type, p_reference_id,
        auth.uid(), p_device_id, p_notes
    );

    RETURN QUERY SELECT v_sold.id, v_before, v_after;
END;
$function$;
revoke all on function public.apply_stock_delta(uuid, text, numeric, text, uuid, text, text, text) from public, anon;
grant execute on function public.apply_stock_delta(uuid, text, numeric, text, uuid, text, text, text) to authenticated, service_role;

-- create_warehouse(uuid, uuid, text)
CREATE OR REPLACE FUNCTION public.create_warehouse(p_company_id uuid, p_branch_id uuid, p_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_name        text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_branch_name text;
  v_dup         text;
  v_id          uuid;
begin
  if not public.has_permission(p_company_id, 'inventory.adjust') then
    raise exception 'مش مسموح لك تضيف مخزن' using errcode = '42501';
  end if;

  if v_name = '' then
    raise exception 'اسم المخزن مطلوب' using errcode = '22023';
  end if;

  if char_length(v_name) > 60 then
    raise exception 'اسم المخزن أطول من 60 حرف' using errcode = '22023';
  end if;

  select b.name into v_branch_name
  from public.branches b
  where b.id = p_branch_id
    and b.company_id = p_company_id;

  if v_branch_name is null then
    raise exception 'الفرع مش تابع للشركة دي' using errcode = '22023';
  end if;

  select w.name into v_dup
  from public.warehouses w
  where w.company_id = p_company_id
    and w.branch_id = p_branch_id
    and w.kind = 'main'
    and lower(btrim(w.name)) = lower(v_name)
  limit 1;

  if v_dup is not null then
    raise exception 'فيه مخزن في الفرع ده بنفس الاسم: %', v_dup using errcode = '23505';
  end if;

  insert into public.warehouses (company_id, branch_id, name, kind, is_active)
  values (p_company_id, p_branch_id, v_name, 'main', true)
  returning id into v_id;

  return jsonb_build_object(
    'warehouse_id', v_id,
    'name',         v_name,
    'branch_id',    p_branch_id,
    'branch_name',  v_branch_name,
    'kind',         'main'
  );
end;
$function$;
revoke all on function public.create_warehouse(uuid, uuid, text) from public, anon;
grant execute on function public.create_warehouse(uuid, uuid, text) to authenticated, service_role;

-- set_stock_movement_cost_from_average()
CREATE OR REPLACE FUNCTION public.set_stock_movement_cost_from_average()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_avg numeric(15,4);
begin
  if new.movement_type = 'sale_out' and new.reference_type = 'sale' then
    null;
  elsif new.movement_type = 'return_in' then
    null;
  else
    return new;
  end if;

  select ib.average_cost into v_avg
    from public.inventory_balances ib
   where ib.branch_id = new.branch_id
     and ib.product_id = new.product_id;

  if v_avg is null or v_avg <= 0 then
    select p.cost_price into v_avg
      from public.products p
     where p.id = new.product_id;
  end if;

  new.unit_cost := coalesce(v_avg, 0);
  return new;
end;
$function$;
revoke all on function public.set_stock_movement_cost_from_average() from public, anon;
grant execute on function public.set_stock_movement_cost_from_average() to authenticated, service_role;

-- stock_breach_is_offline_sale(stock_movements)
CREATE OR REPLACE FUNCTION public.stock_breach_is_offline_sale(p_movement stock_movements)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_movement.movement_type = 'sale_out'
     and p_movement.reference_type = 'sale'
     and p_movement.reference_id is not null
     and exists (
       select 1
       from public.sales s
       where s.id = p_movement.reference_id
         and s.client_uuid is not null
     );
$function$;
revoke all on function public.stock_breach_is_offline_sale(stock_movements) from public, anon;
grant execute on function public.stock_breach_is_offline_sale(stock_movements) to authenticated, service_role;

-- stock_on_hand_by_product(uuid, uuid)
CREATE OR REPLACE FUNCTION public.stock_on_hand_by_product(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, average_cost numeric, stock_value numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with branch as (
    select x.product_id,
           sum(x.quantity_on_hand)                                as qty,
           sum(x.quantity_on_hand * coalesce(x.average_cost, 0))  as val
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  -- مخزون العهد: كل حركة على مخزن نوعه rep_custody. الموجب = بضاعة مع المندوب.
  custody as (
    select sm.product_id,
           sum(sm.quantity) as qty
      from public.stock_movements sm
      join public.warehouses w on w.id = sm.warehouse_id
     where sm.company_id = p_company_id
       and w.kind = 'rep_custody'
       and (p_branch_id is null or w.branch_id = p_branch_id)
     group by sm.product_id
  ),
  merged as (
    select coalesce(b.product_id, c.product_id) as product_id,
           coalesce(b.qty, 0)                   as branch_qty,
           coalesce(b.val, 0)                   as branch_val,
           coalesce(c.qty, 0)                   as custody_qty
      from branch b
      full join custody c on c.product_id = b.product_id
  )
  select m.product_id,
         m.branch_qty + m.custody_qty as quantity_on_hand,
         case when m.branch_qty > 0
              then m.branch_val / m.branch_qty
              else coalesce(p.cost_price, 0)
         end                          as average_cost,
         m.branch_val
           + m.custody_qty * case when m.branch_qty > 0
                                  then m.branch_val / m.branch_qty
                                  else coalesce(p.cost_price, 0)
                             end  as stock_value
    from merged m
    left join public.products p on p.id = m.product_id
   where m.branch_qty + m.custody_qty > 0;
end;
$function$;
revoke all on function public.stock_on_hand_by_product(uuid, uuid) from public, anon;
grant execute on function public.stock_on_hand_by_product(uuid, uuid) to authenticated, service_role;

-- stock_record_negative(stock_movements, numeric, uuid)
CREATE OR REPLACE FUNCTION public.stock_record_negative(p_movement stock_movements, p_shortfall numeric, p_warehouse_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.stock_negative_review (
    company_id, branch_id, warehouse_id, product_id, sale_id, movement_id, shortfall
  ) values (
    p_movement.company_id,
    p_movement.branch_id,
    p_warehouse_id,
    p_movement.product_id,
    p_movement.reference_id,
    p_movement.id,
    p_shortfall
  )
  on conflict (movement_id) do nothing;
end;
$function$;
revoke all on function public.stock_record_negative(stock_movements, numeric, uuid) from public, anon;
grant execute on function public.stock_record_negative(stock_movements, numeric, uuid) to authenticated, service_role;

-- transfer_stock(uuid, uuid, uuid, jsonb, text)
CREATE OR REPLACE FUNCTION public.transfer_stock(p_company_id uuid, p_from_warehouse_id uuid, p_to_warehouse_id uuid, p_items jsonb, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_from_branch uuid;
  v_to_branch   uuid;
  v_from_kind   text;
  v_to_kind     text;
  v_ref         uuid := gen_random_uuid();
  v_item        jsonb;
  v_pid         uuid;
  v_qty         numeric;
  v_avail       numeric;
  v_name        text;
  v_count       int := 0;
begin
  if not public.has_permission(p_company_id, 'inventory.adjust') then
    raise exception 'Permission denied: inventory.adjust required'
      using errcode = '42501';
  end if;

  if p_from_warehouse_id is null or p_to_warehouse_id is null then
    raise exception 'المخزن المصدر والهدف مطلوبين' using errcode = '22023';
  end if;

  if p_from_warehouse_id = p_to_warehouse_id then
    raise exception 'المخزن المصدر والهدف واحد' using errcode = '22023';
  end if;

  select branch_id, kind into v_from_branch, v_from_kind
  from public.warehouses
  where id = p_from_warehouse_id and company_id = p_company_id;

  if v_from_branch is null then
    raise exception 'المخزن المصدر مش تابع للشركة دي' using errcode = '22023';
  end if;

  select branch_id, kind into v_to_branch, v_to_kind
  from public.warehouses
  where id = p_to_warehouse_id and company_id = p_company_id;

  if v_to_branch is null then
    raise exception 'المخزن الهدف مش تابع للشركة دي' using errcode = '22023';
  end if;

  -- التحويل هنا بين مخزنين رئيسيين. عهدة المندوب بتمر على custody_transfer_stock.
  if v_from_kind <> 'main' or v_to_kind <> 'main' then
    raise exception 'التحويل بين المخازن الرئيسية بس (المصدر % / الهدف %)',
      v_from_kind, v_to_kind using errcode = '22023';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'مفيش أصناف في التحويل' using errcode = '22023';
  end if;

  for v_item in select * from jsonb_array_elements(p_items) loop
    v_pid := (v_item->>'product_id')::uuid;
    v_qty := (v_item->>'quantity')::numeric;

    if v_pid is null or v_qty is null or v_qty <= 0 then
      raise exception 'صنف أو كمية غير صحيحة في التحويل: %', v_item
        using errcode = '22023';
    end if;

    if not exists (
      select 1 from public.products
      where id = v_pid and company_id = p_company_id
    ) then
      raise exception 'الصنف % مش تابع للشركة دي', v_pid using errcode = '22023';
    end if;

    select coalesce(quantity_on_hand, 0) into v_avail
    from public.warehouse_balances
    where warehouse_id = p_from_warehouse_id and product_id = v_pid;

    if coalesce(v_avail, 0) < v_qty then
      select name into v_name from public.products where id = v_pid;
      raise exception 'الكمية غير كافية: صنف «%» — المتاح %، المطلوب %',
        coalesce(v_name, v_pid::text), coalesce(v_avail, 0), v_qty
        using errcode = '22023';
    end if;

    insert into public.stock_movements (
      company_id, branch_id, warehouse_id, product_id, movement_type,
      quantity, unit_cost, reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_from_branch, p_from_warehouse_id, v_pid, 'transfer_out',
      -v_qty, null, 'transfer', v_ref, p_notes, auth.uid()
    );

    insert into public.stock_movements (
      company_id, branch_id, warehouse_id, product_id, movement_type,
      quantity, unit_cost, reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_to_branch, p_to_warehouse_id, v_pid, 'transfer_in',
      v_qty, null, 'transfer', v_ref, p_notes, auth.uid()
    );

    v_count := v_count + 1;
  end loop;

  return jsonb_build_object(
    'reference',   v_ref,
    'from',        p_from_warehouse_id,
    'to',          p_to_warehouse_id,
    'items_count', v_count
  );
end;
$function$;
revoke all on function public.transfer_stock(uuid, uuid, uuid, jsonb, text) from public, anon;
grant execute on function public.transfer_stock(uuid, uuid, uuid, jsonb, text) to authenticated, service_role;

-- unit_conversion_factor(uuid, uuid)
CREATE OR REPLACE FUNCTION public.unit_conversion_factor(p_product_id uuid, p_unit_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_base_unit uuid;
  v_factor    numeric;
begin
  if p_product_id is null or p_unit_id is null then
    return 1::numeric;
  end if;

  select default_unit_id into v_base_unit
    from public.products
   where id = p_product_id;

  if v_base_unit is null or p_unit_id = v_base_unit then
    return 1::numeric;
  end if;

  select conversion_factor into v_factor
    from public.product_units
   where product_id = p_product_id
     and unit_id = p_unit_id;

  return coalesce(v_factor, 1::numeric);
end;
$function$;
revoke all on function public.unit_conversion_factor(uuid, uuid) from public, anon;
grant execute on function public.unit_conversion_factor(uuid, uuid) to authenticated, service_role;

do $$
declare
  v_missing text;
begin
  select string_agg(f, ', ') into v_missing from unnest(array['apply_stock_delta','create_warehouse','set_stock_movement_cost_from_average','stock_breach_is_offline_sale','stock_on_hand_by_product','stock_record_negative','transfer_stock','unit_conversion_factor']) f
   where not exists (select 1 from pg_proc p
                        join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = f);
  if v_missing is not null then
    raise exception 'functions missing after migration: %', v_missing;
  end if;
  raise notice '8 function(s) in place';
end $$;

commit;
