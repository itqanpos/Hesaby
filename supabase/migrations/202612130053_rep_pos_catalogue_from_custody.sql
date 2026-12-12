-- ============================================================================
-- Migration : 202612130053_rep_pos_catalogue_from_custody.sql
-- Purpose   : Give the sales-rep POS a catalogue limited to the rep's own
--             custody, so a rep with custody sells from custody only and the
--             products he does not carry never appear.
--
-- Why
--   The rep app's POS reads `get_pos_catalogue(p_company_id, p_branch_id)` —
--   the whole branch catalogue, with branch stock. Meanwhile the sale's stock
--   movement is routed to the rep's custody warehouse by the trigger
--   `aa_stock_movements_fill_warehouse` (migration 202612120021), and that
--   trigger explicitly does not touch `inventory_balances` for a custody
--   warehouse. So today a rep sees and can sell products that are not in his
--   custody, the custody balance goes negative, and a row lands in
--   `stock_negative_review` instead of the sale being refused. The screen
--   promised one thing and the ledger did another.
--
-- What this adds
-- One new function. `get_pos_catalogue` is untouched: the branch POS still
   -- sells the branch catalogue.
--
-- Behaviour
--   * Rep has no custody warehouse (rep_type 'no_custody', or none assigned)
--     → returns exactly what `get_pos_catalogue` returns. Nothing changes for
--     those reps.
--   * Rep has a custody warehouse → the same columns, but only products with
--     a positive balance in that warehouse, and `stock_qty` is the custody
--     quantity rather than the branch quantity. Price and unit columns are
--     the product's own, unchanged.
--
-- What this does not do
--   * It writes no data and moves no balance.
--   * It does not stop a sale that bypasses the screen (the API still accepts
--     it); refusing that belongs in `create_offline_sale`, a separate change.
--   * Historical sales are untouched.
--
-- Safe to run more than once.
-- ============================================================================

begin;

create or replace function public.get_rep_pos_catalogue(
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
  extra_units jsonb
)
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_wh uuid;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  select sr.warehouse_id into v_wh
    from public.sales_reps sr
   where sr.company_id = p_company_id
     and sr.user_id = auth.uid()
     and sr.is_active = true
   limit 1;

  -- No custody: the rep sells from the branch, exactly as before.
  if v_wh is null then
    return query select * from public.get_pos_catalogue(p_company_id, p_branch_id);
    return;
  end if;

  return query
    select
      p.id, p.name, p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price, p.max_selling_price,
      p.barcode, p.sku,
      wb.quantity_on_hand,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id, 'unit_id', pu.unit_id, 'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from public.product_units pu
        join public.units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb)
    from public.products p
    join public.warehouse_balances wb
      on wb.product_id = p.id
     and wb.warehouse_id = v_wh
     and wb.company_id = p_company_id
    left join public.units du on du.id = p.default_unit_id
    where p.company_id = p_company_id
      and p.is_active = true
      and wb.quantity_on_hand > 0
    order by p.name;
end;
$function$;

revoke all on function public.get_rep_pos_catalogue(uuid, uuid) from public;
revoke all on function public.get_rep_pos_catalogue(uuid, uuid) from anon;
grant execute on function public.get_rep_pos_catalogue(uuid, uuid) to authenticated;

notify pgrst, 'reload schema';

commit;
