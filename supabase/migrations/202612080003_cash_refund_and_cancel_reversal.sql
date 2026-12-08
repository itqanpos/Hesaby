-- ============================================================================
-- Migration : 202612080003_cash_refund_and_cancel_reversal.sql
-- Version   : renumbered from 202612080001. 202612080001 is taken by
--             202612080001_company_notifications.sql, which was applied to the
--             live project first and keeps that version. This file was not
--             applied when it was renumbered, and every statement below is
--             idempotent, so running it under the new version is safe.
-- Purpose   : Two holes in the cash register, both of them money that the app
--             said had moved but the drawer never saw.
--
-- 1) A CASH refund never left the drawer.
--    مرتجع جديد with طريقة الاسترداد = نقدي returned the stock (the return
--    trigger did its job) but wrote no cash_transactions row at all, so الخزنة
--    kept the money. Every cash refund silently overstated the till by its
--    amount.
--    Fix: confirming a return whose refund method is cash writes one `out`
--    movement, linked to the return through the new
--    cash_transactions.sale_return_id (which is also the idempotency key).
--
-- 2) Cancelling a PAID invoice left the cash in the drawer.
--    The cancel returned the stock, but the sale's cash movements stayed live
--    (reversed_by null), so الخزنة kept money that belongs to no live invoice.
--    Fix: a confirmed -> cancelled sale writes one compensating movement per
--    live movement it had, and marks the originals with reversed_by.
--
-- 3) A return had no ceiling: 99,999 units of a product with 998 in stock was
--    accepted, inflating both the refund and the stock. Confirming a return
--    now refuses to return more of a product than was sold and not yet
--    returned. A product with no confirmed sale at all is left alone (a shop
--    that started using the app mid-life may legitimately return older goods).
--
-- Nothing here changes how a sale records its money. The existing
-- cash_record_sale_payment() path and its unique index are untouched.
--
-- Run supabase/checks/202612080003_cash_refund_and_cancel_reversal.sql first:
-- it is read-only and shows the constraint on cash_transactions.source_type
-- (this migration refuses to run if that constraint does not allow
-- 'sale_return') and the historic movements that the fix would have caught.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 0) Columns this migration needs
-- ----------------------------------------------------------------------------
-- sale_return_id : the return a refund movement belongs to. Unique, so a
--                  return can never produce two refunds.
-- reversed_by    : set on a movement that has been compensated.
-- reversal_of    : set on the compensating movement itself, so a reversal is
--                  never reversed again by a second run of the same trigger.

alter table public.cash_transactions
  add column if not exists sale_return_id uuid
    references public.sale_returns (id) on delete set null;

alter table public.cash_transactions
  add column if not exists reversed_by uuid
    references public.cash_transactions (id) on delete set null;

alter table public.cash_transactions
  add column if not exists reversal_of uuid
    references public.cash_transactions (id) on delete set null;

create unique index if not exists uniq_cash_transactions_sale_return
  on public.cash_transactions (sale_return_id);

comment on column public.cash_transactions.sale_return_id is
  'The sale_returns row this refund movement was recorded for. One movement
   per return.';
comment on column public.cash_transactions.reversed_by is
  'The compensating movement that cancelled this one. Set when the invoice or
   the return behind it was cancelled.';
comment on column public.cash_transactions.reversal_of is
  'The movement this row compensates. NULL on ordinary movements, so a
   reversal is never reversed twice.';


-- ----------------------------------------------------------------------------
-- 1) Refuse to run on a source_type check that cannot hold 'sale_return'
-- ----------------------------------------------------------------------------
-- A CHECK on cash_transactions.source_type would make the refund insert fail
-- at runtime with a cryptic error. Fail here instead, before anything changed,
-- and say what to do.

do $$
declare
  v_def text;
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
   where n.nspname = 'public'
     and t.relname = 'cash_transactions'
     and c.contype = 'c'
     and pg_get_constraintdef(c.oid) ilike '%source_type%'
   limit 1;

  if v_def is not null and v_def not ilike '%sale_return%' then
    raise exception
      'cash_transactions.source_type has a CHECK that does not allow the value sale_return: %',
      v_def
      using hint = 'Widen it first, for example: alter table public.cash_transactions drop constraint <name>, add constraint <name> check (source_type in (... , ''sale_return'')); then run this migration again.';
  end if;
end $$;


-- ----------------------------------------------------------------------------
-- 2) One helper that compensates every live movement of a source
-- ----------------------------------------------------------------------------

create or replace function public.cash_reverse_source(
  p_company_id uuid,
  p_source_type text,
  p_source_id   uuid,
  p_reference   text,
  p_actor       uuid
)
returns numeric
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row      record;
  v_new_id   uuid;
  v_total    numeric(15,4) := 0;
  v_direction text;
begin
  for v_row in
    select id, company_id, account_id, category_id, direction, amount,
           reference, transaction_date
      from public.cash_transactions
     where company_id  = p_company_id
       and source_type = p_source_type
       and source_id   = p_source_id
       and reversed_by is null
       and reversal_of is null
     order by transaction_date, created_at, id
  loop
    v_direction := case when v_row.direction = 'in' then 'out' else 'in' end;

    insert into public.cash_transactions (
      company_id, account_id, category_id, direction, amount,
      source_type, source_id, reference, notes, recorded_by,
      reversal_of, transaction_date
    ) values (
      v_row.company_id,
      v_row.account_id,
      v_row.category_id,
      v_direction,
      v_row.amount,
      p_source_type,
      p_source_id,
      p_reference,
      'عكس الحركة: ' || coalesce(v_row.reference, ''),
      coalesce(p_actor, auth.uid()),
      v_row.id,
      now()
    )
    returning id into v_new_id;

    update public.cash_transactions
       set reversed_by = v_new_id
     where id = v_row.id;

    v_total := v_total + v_row.amount;
  end loop;

  return v_total;
end;
$$;

comment on function public.cash_reverse_source(uuid, text, uuid, text, uuid) is
  'Writes one compensating movement for every live movement of a source and
   marks the originals as reversed. Returns the total compensated.';

revoke all on function public.cash_reverse_source(uuid, text, uuid, text, uuid)
  from anon, public;


-- ----------------------------------------------------------------------------
-- 3) A confirmed sale that is cancelled gives its money back to the drawer
-- ----------------------------------------------------------------------------

create or replace function public.trg_cash_reverse_sale_cancel()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.cash_reverse_source(
    new.company_id,
    'sale',
    new.id,
    'إلغاء فاتورة — عكس التحصيل',
    auth.uid()
  );
  return null;
end;
$$;

comment on function public.trg_cash_reverse_sale_cancel() is
  'Compensates the cash movements of a sale when it is cancelled, so the
   register stops counting money that belongs to no live invoice.';

drop trigger if exists trg_cash_sale_cancel on public.sales;
create trigger trg_cash_sale_cancel
after update on public.sales
for each row
when (old.status = 'confirmed' and new.status = 'cancelled')
execute function public.trg_cash_reverse_sale_cancel();


-- ----------------------------------------------------------------------------
-- 4) A confirmed return with a cash refund takes the money out of the drawer
-- ----------------------------------------------------------------------------

create or replace function public.trg_cash_from_sale_return()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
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

  select coalesce(sum(coalesce(line_total, quantity * unit_price)), 0)
    into v_total
    from public.sale_return_items
   where return_id = new.id;

  if v_total <= 0 then
    v_total := coalesce(new.total, 0);
  end if;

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
$$;

comment on function public.trg_cash_from_sale_return() is
  'Records the cash-out movement of a confirmed return whose refund method is
   cash. One movement per return.';

-- Two triggers, not one, so that an edit to a return that is already
-- confirmed never moves money. A single AFTER INSERT OR UPDATE trigger cannot
-- tell the two apart in its WHEN clause (OLD is not available on INSERT), so
-- it would write a refund the first time anybody edited an old confirmed
-- return, for example to correct a note. Money moves exactly twice in the life
-- of a return: when it becomes confirmed, and when a confirmed one is
-- cancelled (section 5).
drop trigger if exists trg_cash_sale_return_confirm on public.sale_returns;
drop trigger if exists trg_cash_sale_return_insert on public.sale_returns;

create trigger trg_cash_sale_return_insert
after insert on public.sale_returns
for each row
when (new.status = 'confirmed')
execute function public.trg_cash_from_sale_return();

create trigger trg_cash_sale_return_confirm
after update on public.sale_returns
for each row
when (old.status is distinct from 'confirmed' and new.status = 'confirmed')
execute function public.trg_cash_from_sale_return();


-- ----------------------------------------------------------------------------
-- 5) A cancelled return puts the refunded money back
-- ----------------------------------------------------------------------------

create or replace function public.trg_cash_reverse_return_cancel()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.cash_reverse_source(
    new.company_id,
    'sale_return',
    new.id,
    'إلغاء مرتجع — عكس الاسترداد',
    auth.uid()
  );
  return null;
end;
$$;

drop trigger if exists trg_cash_sale_return_cancel on public.sale_returns;
create trigger trg_cash_sale_return_cancel
after update on public.sale_returns
for each row
when (old.status = 'confirmed' and new.status = 'cancelled')
execute function public.trg_cash_reverse_return_cancel();


-- ----------------------------------------------------------------------------
-- 6) A return cannot give back more of a product than was sold
-- ----------------------------------------------------------------------------
-- The ceiling is per product, across every confirmed invoice, minus what
-- already came back on confirmed returns. A product with no confirmed sale at
-- all is left alone: a shop that started using the app mid-life may still need
-- to return goods it sold before that.

create or replace function public.trg_sale_return_check_ceiling()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_item     record;
  v_sold     numeric(15,4);
  v_returned numeric(15,4);
  v_available numeric(15,4);
begin
  for v_item in
    select product_id, sum(coalesce(quantity, 0)) as quantity
      from public.sale_return_items
     where return_id = new.id
     group by product_id
  loop
    select coalesce(sum(si.quantity), 0)
      into v_sold
      from public.sale_items si
      join public.sales s on s.id = si.sale_id
     where si.company_id  = new.company_id
       and si.product_id  = v_item.product_id
       and s.status       = 'confirmed';

    if v_sold <= 0 then
      continue;
    end if;

    select coalesce(sum(sri.quantity), 0)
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

  return null;
end;
$$;

comment on function public.trg_sale_return_check_ceiling() is
  'Refuses to confirm a return that gives back more of a product than was sold
   and not yet returned.';

drop trigger if exists trg_sale_return_ceiling on public.sale_returns;
create trigger trg_sale_return_ceiling
before update on public.sale_returns
for each row
when (old.status is distinct from 'confirmed' and new.status = 'confirmed')
execute function public.trg_sale_return_check_ceiling();


-- ----------------------------------------------------------------------------
-- 7) Reload the PostgREST schema cache
-- ----------------------------------------------------------------------------

notify pgrst, 'reload schema';


-- ============================================================================
-- End of migration
-- ============================================================================
