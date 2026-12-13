-- ============================================================================
-- 202612130067_custody_transfer_availability_from_warehouse.sql
-- PREPARED ONLY — NOT EXECUTED. Needs the owner's approval before it runs.
--
-- Problem
--   public.custody_transfer_stock(p_company_id, p_rep_id, p_direction, p_items, p_notes)
--   decides whether the source has enough stock by reading public.inventory_balances
--   for the branch. That table holds the NET for the branch (main warehouses plus
--   rep custody warehouses), not the stock of the warehouse the transfer actually
--   takes from. Two consequences:
--     1. A rep whose custody is negative drags the branch net down, so the function
--        reports "Insufficient stock" for a main warehouse that visibly holds the
--        goods. A rep with a negative custody balance can never be loaded.
--     2. The check does not reflect which warehouse the custody_out row will be
--        booked against, so the number checked and the number moved can differ.
--   Evidence on production (company محمد, 2026-12-13): 10 products sat at -24 units
--   in a rep custody warehouse that had never received a custody_in, while the main
--   warehouse ledger held enough stock for every one of them; the transfer was
--   refused with "Insufficient stock for product ...: available 0, requested 2".
--
-- What this changes
--   1. Availability is read from public.warehouse_balances for the SOURCE warehouse
--      (v_from_wh), which is exactly the warehouse the movement is booked against.
--      Works for both directions: 'assign' reads the main warehouse, 'return' reads
--      the rep custody warehouse.
--   2. The main warehouse is chosen deterministically (oldest created_at, then id).
--      The current body uses `limit 1` with no ORDER BY, so the source warehouse can
--      change between runs.
--   Everything else is unchanged: the role check (owner/admin/manager), the direction
--   check, the items validation, the shared reference id, and the pair of
--   custody_out / custody_in rows.
--
-- What this does NOT do
--   * It does not touch any existing balance or movement. Data repair stays a
--     separate, approved step.
--   * It does not change apply_stock_movement(), which still guards the branch net.
--     A custody_out against a main warehouse whose branch net is already zero will
--     still be refused by that trigger; that is a separate decision.
-- ============================================================================

begin;

create or replace function public.custody_transfer_stock(
  p_company_id uuid,
  p_rep_id uuid,
  p_direction text,
  p_items jsonb,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_rep_wh uuid; v_main_wh uuid; v_from_wh uuid; v_to_wh uuid;
  v_from_branch uuid; v_to_branch uuid; v_from_kind text;
  v_ref uuid := gen_random_uuid(); v_item jsonb;
  v_product_id uuid; v_unit_id uuid; v_quantity numeric; v_available numeric;
  v_processed jsonb := '[]'::jsonb;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;
  if p_direction not in ('assign','return') then raise exception 'Invalid direction: %', p_direction; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'items must be non-empty array'; end if;

  select sr.warehouse_id into v_rep_wh from public.sales_reps sr where sr.id = p_rep_id and sr.company_id = p_company_id;
  if v_rep_wh is null then raise exception 'Rep % has no custody warehouse', p_rep_id; end if;

  -- deterministic choice of the main warehouse (was: limit 1 with no ORDER BY)
  select w.id into v_main_wh
    from public.warehouses w
   where w.company_id = p_company_id and w.kind = 'main'
   order by w.created_at nulls last, w.id
   limit 1;
  if v_main_wh is null then raise exception 'No main warehouse'; end if;

  if p_direction = 'assign' then v_from_wh := v_main_wh; v_to_wh := v_rep_wh;
  else v_from_wh := v_rep_wh; v_to_wh := v_main_wh; end if;

  select w.kind, coalesce(w.branch_id, (select b.id from public.branches b where b.company_id = p_company_id limit 1))
    into v_from_kind, v_from_branch from public.warehouses w where w.id = v_from_wh;

  select coalesce(w.branch_id, (select b.id from public.branches b where b.company_id = p_company_id limit 1))
    into v_to_branch from public.warehouses w where w.id = v_to_wh;

  if v_from_branch is null or v_to_branch is null then raise exception 'Cannot resolve branch'; end if;

  for v_item in select jsonb_array_elements(p_items) loop
    v_product_id := nullif(v_item->>'product_id','')::uuid;
    v_quantity   := nullif(v_item->>'quantity','')::numeric;
    if v_product_id is null or v_quantity is null or v_quantity <= 0 then
      raise exception 'Invalid item: product_id=%, quantity=%', v_product_id, v_quantity; end if;

    select p.default_unit_id into v_unit_id from public.products p where p.id = v_product_id and p.company_id = p_company_id;

    -- availability from the SOURCE WAREHOUSE ledger, for both directions
    select coalesce(quantity_on_hand, 0) into v_available
      from public.warehouse_balances
     where warehouse_id = v_from_wh and product_id = v_product_id;

    if coalesce(v_available, 0) < v_quantity then
      raise exception 'Insufficient stock in warehouse % for product %: available %, requested %',
        v_from_wh, v_product_id, coalesce(v_available, 0), v_quantity;
    end if;

    insert into public.stock_movements (
      company_id, branch_id, product_id, warehouse_id, unit_id,
      movement_type, quantity, unit_cost,
      reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_from_branch, v_product_id, v_from_wh, v_unit_id,
      'custody_out', -v_quantity, null,
      'custody_transfer', v_ref, p_notes, auth.uid()
    );

    insert into public.stock_movements (
      company_id, branch_id, product_id, warehouse_id, unit_id,
      movement_type, quantity, unit_cost,
      reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_to_branch, v_product_id, v_to_wh, v_unit_id,
      'custody_in', v_quantity, null,
      'custody_transfer', v_ref, p_notes, auth.uid()
    );

    v_processed := v_processed || jsonb_build_object('product_id', v_product_id, 'quantity', v_quantity);
  end loop;

  return jsonb_build_object(
    'reference', v_ref, 'direction', p_direction,
    'from_warehouse', v_from_wh, 'to_warehouse', v_to_wh,
    'items_count', jsonb_array_length(v_processed), 'items', v_processed
  );
end $function$;

-- verification: the new body must read the source warehouse ledger, not the branch net
do $$
declare
  v_src text;
begin
  select prosrc into v_src from pg_proc where oid = 'public.custody_transfer_stock(uuid,uuid,text,jsonb,text)'::regprocedure;
  if v_src is null then
    raise exception 'custody_transfer_stock is missing after the replace';
  end if;
  if position('from public.warehouse_balances' in v_src) = 0 then
    raise exception 'the new body does not read warehouse_balances';
  end if;
  if position('from public.inventory_balances' in v_src) > 0 then
    raise exception 'the new body still reads inventory_balances';
  end if;
  raise notice 'custody_transfer_stock now checks availability from warehouse_balances of the source warehouse';
end $$;

commit;
