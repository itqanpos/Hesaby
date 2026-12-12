-- ============================================================================
-- Migration : 202612120001_sale_return_net_refund_and_tax.sql
-- Purpose   : A return gives back what the customer actually paid, carries its
--             share of the invoice's discount and VAT, and splits into cash
--             (up to what was collected) plus a credit on the customer's
--             balance.
--
-- The accounting rule, as the accountant put it on 2026-12-12:
--   R = the returned goods' share of the invoice net of discount, plus that
--       share of the invoice VAT.
--   C = min(R, what was collected on the invoice and not yet refunded in cash
--       or by card).
--   R - C is credited to the customer's balance (which may go negative).
--   The balance moves by R - C only: the cash part already left the drawer
--   and does not reduce the debt.
--
-- What was wrong before (live bodies dumped 2026-12-12, see provenance below):
--
-- 1) THE REFUND WAS THE LIST PRICE.
--    recompute_sale_return_totals() summed sale_return_items.line_total (unit
--    price x quantity) and never allocated the invoice's own discount or VAT:
--    discount and tax_amount stayed 0. A customer who bought 10 units at 100
--    with a 100 invoice discount and returned 2 units was owed 180 and was
--    given 200; and the VAT charged on those 2 units was never reversed, so
--    the VAT return overstates output tax by the same amount.
--
-- 2) THE CASH REFUND PAID THE GROSS, NOT THE TOTAL.
--    trg_cash_from_sale_return() took sum(line_total) and only fell back to
--    new.total when that was zero, so the drawer paid the pre-discount,
--    pre-VAT figure.
--
-- 3) NOTHING LIMITED THE REFUND TO WHAT WAS COLLECTED.
--    A return on an unpaid invoice took cash out of the drawer and left the
--    debt standing.
--
-- 4) A CARD REFUND LEFT NO TRACE.
--    Card refunds wrote no movement at all, so the money left the bank account
--    and appeared in no report.
--
-- 5) THE RETURNED GOODS CAME BACK AT NO COST.
--    return_in movements were written without unit_cost, so the profit report
--    reversed revenue but not cost of goods sold.
--
-- 6) A UNIT CONVERSION SLIPPED PAST THE QUANTITY CEILING.
--    Ceilings compared raw quantities, so returning one carton of 12 and then
--    12 single pieces returned 13 pieces from a 12-piece line. Both the
--    per-line check and the company-wide ceiling now compare base units.
--
-- Provenance: the function bodies below are the live definitions (dumped with
-- pg_get_functiondef on 2026-12-12) with only the changes named above applied.
-- Nothing else in them was touched.
--
-- Data: two new columns on sale_returns. Existing confirmed returns are
-- backfilled from their stored refund_method so their history stays coherent:
-- a confirmed cash or card return was paid in cash, a credit note was credited.
--
-- Safe to re-run: add-column-if-not-exists, create-or-replace, drop-if-exists.
-- Run it inside begin/rollback first if you want to see it change nothing.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 0) How much of the return was cash and how much was credit
-- ----------------------------------------------------------------------------

alter table public.sale_returns
  add column if not exists cash_refund_amount numeric(15,4) not null default 0,
  add column if not exists credit_amount      numeric(15,4) not null default 0;

comment on column public.sale_returns.cash_refund_amount is
  'The part of the return paid out in cash or by card when it was confirmed.
   Capped at the invoice paid_amount minus earlier cash and card refunds.';
comment on column public.sale_returns.credit_amount is
  'The part of the return credited to the customer balance. total =
   cash_refund_amount + credit_amount.';

-- Backfill, so a confirmed return recorded before this migration keeps the
-- split its refund_method says it had. Only zero rows are touched.
update public.sale_returns
   set cash_refund_amount = total
 where status = 'confirmed'
   and refund_method in ('cash', 'card')
   and cash_refund_amount = 0;

update public.sale_returns
   set credit_amount = total
 where status = 'confirmed'
   and refund_method = 'credit_note'
   and credit_amount = 0;


-- ----------------------------------------------------------------------------
-- 1) The return carries its share of the invoice's discount and VAT
-- ----------------------------------------------------------------------------

create or replace function public.recompute_sale_return_totals()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_return_id      uuid;
  v_sale_id        uuid;
  v_subtotal       numeric(15,4);
  v_sale_subtotal  numeric(15,4);
  v_sale_discount  numeric(15,4);
  v_sale_tax       numeric(15,4);
  v_discount       numeric(15,4) := 0;
  v_tax            numeric(15,4) := 0;
begin
  v_return_id := coalesce(new.return_id, old.return_id);

  select coalesce(sum(line_total), 0)
    into v_subtotal
    from public.sale_return_items
   where return_id = v_return_id;

  select sale_id
    into v_sale_id
    from public.sale_returns
   where id = v_return_id;

  -- A standalone return has no invoice to take a share of: discount and VAT
  -- stay zero, exactly as before.
  if v_sale_id is not null then
    select s.subtotal, s.discount, s.tax_amount
      into v_sale_subtotal, v_sale_discount, v_sale_tax
      from public.sales s
     where s.id = v_sale_id;

    if coalesce(v_sale_subtotal, 0) > 0 then
      -- The returned lines' gross value as a fraction of the invoice's gross
      -- subtotal decides the share of both the invoice discount and the
      -- invoice VAT. Line share = line_total / subtotal; net = share x
      -- (subtotal - discount); VAT = net x (tax / (subtotal - discount)),
      -- which is the same as share x tax.
      v_discount := round(
        coalesce(v_sale_discount, 0) * (v_subtotal / v_sale_subtotal), 4
      );
      v_tax := round(
        coalesce(v_sale_tax, 0) * (v_subtotal / v_sale_subtotal), 4
      );
    end if;
  end if;

  update public.sale_returns
     set subtotal   = v_subtotal,
         discount   = v_discount,
         tax_amount = v_tax,
         total      = greatest(v_subtotal - v_discount + v_tax, 0)
   where id = v_return_id;

  return coalesce(new, old);
end;
$function$;

comment on function public.recompute_sale_return_totals() is
  'Keeps sale_returns.subtotal/discount/tax_amount/total in step with the
   return lines. discount and tax_amount are the invoice''s own discount and
   VAT apportioned to the returned lines by their share of the invoice''s gross
   subtotal, so a return is worth the net-of-discount, VAT-inclusive value.';


-- ----------------------------------------------------------------------------
-- 2) Confirming a return: split it, bring the goods back at their real cost,
--    and move the balance by the credited part only
-- ----------------------------------------------------------------------------

create or replace function public.apply_sale_return_status_change()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_item           record;
  v_sale_status    text;
  v_factor         numeric;
  v_paid           numeric(15,4);
  v_refunded       numeric(15,4);
  v_available      numeric(15,4);
  v_cash           numeric(15,4) := 0;
  v_credit         numeric(15,4) := 0;
  v_unit_cost      numeric(15,4);
begin
  if old.status = 'cancelled' then
    raise exception 'Cannot modify a cancelled return'
      using errcode = '23514';
  end if;

  if old.status = 'draft' and new.status = 'confirmed' then
    if not exists (
      select 1 from public.sale_return_items where return_id = new.id
    ) then
      raise exception 'Cannot confirm a return without items'
        using errcode = '23514';
    end if;

    if new.refund_method = 'credit_note' and new.customer_id is null then
      raise exception 'credit_note refund requires a customer'
        using errcode = '23514';
    end if;

    -- A return with no invoice has nothing to pay money out of and no invoice
    -- to measure it against: it always lands on a customer's balance, so a
    -- customer is required.
    if new.sale_id is null and new.customer_id is null then
      raise exception 'standalone return requires a customer'
        using errcode = '23514',
              hint = 'اختر عميلًا للمرتجع المستقل.';
    end if;

    if new.sale_id is not null then
      select status into v_sale_status
        from public.sales
       where id = new.sale_id
         and company_id = new.company_id;

      if v_sale_status != 'confirmed' then
        raise exception 'Cannot confirm a return for a non-confirmed sale'
          using errcode = '23514';
      end if;
    end if;

    -- ------------------------------------------------------------------
    -- The split: cash up to what was collected, the rest as credit
    -- ------------------------------------------------------------------
    if new.refund_method in ('cash', 'card') then
      if new.sale_id is not null then
        select coalesce(s.paid_amount, 0)
          into v_paid
          from public.sales s
         where s.id = new.sale_id
           and s.company_id = new.company_id;

        select coalesce(sum(r.cash_refund_amount), 0)
          into v_refunded
          from public.sale_returns r
         where r.sale_id = new.sale_id
           and r.company_id = new.company_id
           and r.status = 'confirmed'
           and r.refund_method in ('cash', 'card')
           and r.id <> new.id;

        v_available := greatest(coalesce(v_paid, 0) - coalesce(v_refunded, 0), 0);
        v_cash := least(coalesce(new.total, 0), v_available);
        v_credit := coalesce(new.total, 0) - v_cash;

        if v_credit > 0 and new.customer_id is null then
          raise exception
            'refund exceeds the amount collected on the invoice (collected %, already refunded %, this return %) and the return has no customer',
            coalesce(v_paid, 0), coalesce(v_refunded, 0), coalesce(new.total, 0)
            using errcode = '23514',
                  hint = 'Register a customer on the invoice so the rest can be credited, or reduce the returned quantity.';
        end if;
      else
        raise exception
          'a standalone return is credited to the customer balance only'
          using errcode = '23514',
                hint = 'المرتجع بدون فاتورة يُضاف رصيدًا فقط.';
      end if;
    elsif new.refund_method = 'credit_note' then
      -- "خصم من الرصيد", which is the only refund a standalone return may
      -- take (the cash and card branch above refuses those).
      v_cash := 0;
      v_credit := coalesce(new.total, 0);
    else
      -- "بدون استرداد": goods come back, no money and no credit move.
      v_cash := 0;
      v_credit := 0;
    end if;

    new.cash_refund_amount := v_cash;
    new.credit_amount := v_credit;

    -- ------------------------------------------------------------------
    -- Stock comes back at the cost it left with
    -- ------------------------------------------------------------------
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      v_unit_cost := null;

      -- The weighted cost the goods left with on the original invoice, so the
      -- profit report reverses the same cost it charged.
      if new.sale_id is not null then
        select case
                 when sum(abs(sm.quantity)) > 0
                 then sum(abs(sm.quantity) * coalesce(sm.unit_cost, 0))
                      / sum(abs(sm.quantity))
                 else null
               end
          into v_unit_cost
          from public.stock_movements sm
         where sm.reference_type = 'sale'
           and sm.reference_id = new.sale_id
           and sm.movement_type = 'sale_out'
           and sm.product_id = v_item.product_id;
      end if;

      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity, unit_cost,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'return_in', v_item.quantity * v_factor, v_unit_cost,
        'sale_return', new.id, new.created_by
      );
    end loop;

    -- Only the credited part touches the balance: the cash part already left
    -- the drawer and does not reduce what the customer owes.
    if v_credit > 0 and new.customer_id is not null then
      update public.customers
         set balance = balance - v_credit
       where id = new.customer_id
         and company_id = new.company_id;
    end if;

    new.confirmed_at := coalesce(new.confirmed_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'cancelled' then
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      -- Negative: taking stock back out when the return is cancelled.
      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'sale_out', -(v_item.quantity * v_factor),
        'sale_return_cancel', new.id, new.created_by
      );
    end loop;

    -- The cash part is reversed by trg_cash_reverse_return_cancel; the credited
    -- part goes back on the balance here.
    if coalesce(old.credit_amount, 0) > 0 and old.customer_id is not null then
      update public.customers
         set balance = balance + old.credit_amount
       where id = old.customer_id
         and company_id = old.company_id;
    end if;

    new.cancelled_at := coalesce(new.cancelled_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'confirmed' then
    if new.total != old.total
       or new.sale_id != old.sale_id
       or new.branch_id != old.branch_id
       or new.refund_method != old.refund_method
       or new.customer_id is distinct from old.customer_id
    then
      raise exception 'Cannot modify a confirmed return except notes'
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$;

comment on function public.apply_sale_return_status_change() is
  'On confirm: splits the return into cash (capped at the invoice''s unrefunded
   paid amount) and credit, brings the goods back into stock at the cost they
   left with, and reduces the customer balance by the credited part only. On
   cancel: reverses stock and the credited part; the cash movement is reversed
   by trg_cash_reverse_return_cancel.';


-- ----------------------------------------------------------------------------
-- 3) The cash refund pays the cash part
-- ----------------------------------------------------------------------------

create or replace function public.trg_cash_from_sale_return()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_total    numeric(15,4) := 0;
  v_account  uuid;
  v_category uuid;
begin
  -- Only cash leaves the drawer. A card refund, a credit note and "no refund"
  -- are not cash movements.
  if new.refund_method is distinct from 'cash' then
    return null;
  end if;

  -- One refund per return, whatever brings us here.
  if exists (
    select 1 from public.cash_transactions where sale_return_id = new.id
  ) then
    return null;
  end if;

  -- The cash part only: what was collected and not yet given back.
  v_total := coalesce(new.cash_refund_amount, 0);

  if v_total <= 0 then
    return null;
  end if;

  v_account := public.cash_default_account_id(new.company_id, 'cash');
  if v_account is null then
    -- No cash account in this company: nothing to move.
    return null;
  end if;

  v_category := public.cash_category_id(new.company_id, 'استرداد نقدي');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by,
    sale_return_id, transaction_date
  ) values (
    new.company_id,
    v_account,
    v_category,
    'out',
    v_total,
    'sale_return',
    new.id,
    'استرداد نقدي لمرتجع',
    'مرتجع نقدي',
    coalesce(new.created_by, auth.uid()),
    new.id,
    now()
  );

  return null;
end;
$function$;

comment on function public.trg_cash_from_sale_return() is
  'Records the cash-out movement of a confirmed return whose refund method is
   cash. The amount is sale_returns.cash_refund_amount: the part of the return
   that was actually collected on the invoice.';


-- ----------------------------------------------------------------------------
-- 4) A card refund leaves a trace on the card account
-- ----------------------------------------------------------------------------

create or replace function public.trg_cash_from_sale_return_card()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_total    numeric(15,4) := 0;
  v_account  uuid;
  v_category uuid;
begin
  if new.refund_method is distinct from 'card' then
    return null;
  end if;

  if exists (
    select 1 from public.cash_transactions where sale_return_id = new.id
  ) then
    return null;
  end if;

  v_total := coalesce(new.cash_refund_amount, 0);

  if v_total <= 0 then
    return null;
  end if;

  v_account := public.cash_default_account_id(new.company_id, 'card');
  if v_account is null then
    -- No card or bank account in this company: nothing to move.
    return null;
  end if;

  v_category := public.cash_category_id(new.company_id, 'استرداد بالبطاقة');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by,
    sale_return_id, transaction_date
  ) values (
    new.company_id,
    v_account,
    v_category,
    'out',
    v_total,
    'sale_return',
    new.id,
    'استرداد بالبطاقة لمرتجع',
    'مرتجع بالبطاقة',
    coalesce(new.created_by, auth.uid()),
    new.id,
    now()
  );

  return null;
end;
$function$;

comment on function public.trg_cash_from_sale_return_card() is
  'Records the out movement on the card/bank account of a confirmed return
   refunded by card. Not a cash drawer movement, so the shift guard leaves it
   alone.';

drop trigger if exists trg_cash_sale_return_card_insert on public.sale_returns;
drop trigger if exists trg_cash_sale_return_card_confirm on public.sale_returns;

create trigger trg_cash_sale_return_card_insert
after insert on public.sale_returns
for each row
when (new.status = 'confirmed')
execute function public.trg_cash_from_sale_return_card();

create trigger trg_cash_sale_return_card_confirm
after update on public.sale_returns
for each row
when (old.status is distinct from 'confirmed' and new.status = 'confirmed')
execute function public.trg_cash_from_sale_return_card();


-- ----------------------------------------------------------------------------
-- 5) Quantity ceilings compare base units, so a carton cannot hide pieces
-- ----------------------------------------------------------------------------

create or replace function public.validate_sale_return_item_quantity()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_original      numeric(15,4);
  v_original_unit uuid;
  v_original_base numeric(15,4);
  v_returned_base numeric(15,4);
  v_new_base      numeric(15,4);
begin
  -- A standalone return has no original line to compare with (the "return any
  -- product" feature); the company-wide ceiling still covers it.
  if new.sale_item_id is null then
    return new;
  end if;

  select quantity, unit_id
    into v_original, v_original_unit
    from public.sale_items
   where id = new.sale_item_id
     and company_id = new.company_id;

  if not found then
    raise exception 'Original sale item not found'
      using errcode = '23503';
  end if;

  v_original_base := coalesce(v_original, 0)
    * public.unit_conversion_factor(new.product_id, v_original_unit);
  v_new_base := coalesce(new.quantity, 0)
    * public.unit_conversion_factor(new.product_id, new.unit_id);

  select coalesce(sum(
           sri.quantity
             * public.unit_conversion_factor(sri.product_id, sri.unit_id)
         ), 0)
    into v_returned_base
    from public.sale_return_items sri
    join public.sale_returns sr on sr.id = sri.return_id
   where sri.sale_item_id = new.sale_item_id
     and sr.status <> 'cancelled'
     and sri.id <> new.id;

  if v_returned_base + v_new_base > v_original_base + 0.0001 then
    raise exception
      'exceeds remaining returnable quantity (% available, in the product''s base unit)',
      (v_original_base - v_returned_base)
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

comment on function public.validate_sale_return_item_quantity() is
  'Refuses a return line that gives back more of a sold line than was sold,
   comparing quantities in the product''s base unit so a carton and its pieces
   cannot be returned twice.';


create or replace function public.trg_sale_return_check_ceiling()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_item      record;
  v_sold      numeric(15,4);
  v_returned  numeric(15,4);
  v_available numeric(15,4);
begin
  for v_item in
    select product_id,
           sum(
             coalesce(quantity, 0)
               * public.unit_conversion_factor(product_id, unit_id)
           ) as quantity
      from public.sale_return_items
     where return_id = new.id
     group by product_id
  loop
    select coalesce(sum(
             si.quantity
               * public.unit_conversion_factor(si.product_id, si.unit_id)
           ), 0)
      into v_sold
      from public.sale_items si
      join public.sales s on s.id = si.sale_id
     where si.company_id  = new.company_id
       and si.product_id  = v_item.product_id
       and s.status       = 'confirmed';

    if v_sold <= 0 then
      continue;
    end if;

    select coalesce(sum(
             sri.quantity
               * public.unit_conversion_factor(sri.product_id, sri.unit_id)
           ), 0)
      into v_returned
      from public.sale_return_items sri
      join public.sale_returns sr on sr.id = sri.return_id
     where sr.company_id  = new.company_id
       and sri.product_id = v_item.product_id
       and sr.status      = 'confirmed'
       and sr.id         <> new.id;

    v_available := v_sold - v_returned;

    if v_item.quantity > v_available then
      raise exception
        'exceeds remaining returnable quantity (product %, available %)',
        v_item.product_id, v_available
        using errcode = 'check_violation';
    end if;
  end loop;

  return new;
end;
$function$;

comment on function public.trg_sale_return_check_ceiling() is
  'Refuses to confirm a return that gives back more of a product than the
   company sold and has not yet taken back, in the product''s base unit.
   BEFORE UPDATE: returns the row so the update is not cancelled.';


-- ----------------------------------------------------------------------------
-- Post-run check (by hand, not part of the migration)
--
--   select pg_get_functiondef('public.recompute_sale_return_totals'::regproc);
--   select pg_get_functiondef('public.apply_sale_return_status_change'::regproc);
--   select pg_get_functiondef('public.trg_cash_from_sale_return'::regproc);
--   select tgname from pg_trigger
--    where tgrelid = 'public.sale_returns'::regclass and not tgisinternal;
--
-- Expected: the recompute body mentions v_sale_discount and v_sale_tax, the
-- status-change body mentions cash_refund_amount and credit_amount, the cash
-- trigger assigns v_total := coalesce(new.cash_refund_amount, 0), and
-- trg_cash_sale_return_card_confirm exists.
--
-- Worked example to check against the accountant's numbers:
--   invoice net 500, VAT 70, total 570.
--   paid 0   -> balance 570, return 114: cash 0,   credit 114, balance 456
--   paid 300 -> balance 270, return 114: cash 114, credit 0,   balance 270
--   paid 300 -> second return 114: cash available 300 - 114 = 186
-- ============================================================================
