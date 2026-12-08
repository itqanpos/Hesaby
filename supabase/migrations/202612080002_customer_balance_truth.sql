-- ============================================================================
-- Migration : 202612080002_customer_balance_truth.sql
-- Purpose   : customers.balance is the money the customer owes. It was drifting
--             for two reasons, both of them in the database:
--
--   1) The balance trigger only ran AFTER UPDATE. A sale that arrived already
--      confirmed never went draft -> confirmed, so it never added its unpaid
--      remainder to the customer's balance. 98 sales in one real company were
--      created that way, which is the whole drift.
--
--   2) The column was constrained to balance >= 0 and every subtraction was
--      written as greatest(balance - x, 0). A payment larger than the balance
--      had its excess thrown away instead of becoming a credit, and the same
--      happened when a confirmed sale was cancelled. The money was simply
--      lost from the ledger.
--
--   This migration makes the balance signed (negative = the customer is in
--   credit, which the app already renders in teal), removes the floors, and
--   adds the missing insert case. It does NOT rewrite existing balances: that
--   is 202612080002_customer_balance_repair.sql, run separately, company by
--   company, after the checks file.
-- ============================================================================

begin;


-- ----------------------------------------------------------------------------
-- 1) The balance may go negative: negative means credit.
-- ----------------------------------------------------------------------------
alter table public.customers
  drop constraint if exists customers_balance_non_negative;

comment on column public.customers.balance is
  'Money the customer owes. Positive = he owes the shop, negative = he is in
   credit. Increased by every confirmed sale''s unpaid remainder and decreased
   by every payment received. Never floored: a payment above the balance turns
   the balance negative instead of being discarded.';


-- ----------------------------------------------------------------------------
-- 2) A payment always lands in full.
-- ----------------------------------------------------------------------------
create or replace function public.apply_customer_payment()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  update public.customers
     set balance = balance - new.amount
   where id = new.customer_id;

  return new;
end;
$$;

comment on function public.apply_customer_payment() is
  'Reduces the customer balance by the recorded payment amount. A payment above
   the balance leaves a credit (a negative balance) rather than being clamped.';


-- ----------------------------------------------------------------------------
-- 3) The sale balance trigger covers inserts as well as updates, and no longer
--    floors the cancel path.
-- ----------------------------------------------------------------------------
create or replace function public.apply_sale_balance_change()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_delta numeric(15,4);
begin
  if new.customer_id is null then
    return new;
  end if;

  -- A sale that is born confirmed: the app inserts the invoice, then confirms
  -- it, but nothing stops a sale from being written straight in as confirmed
  -- (an import, a fix, a future code path). That case used to add nothing.
  if tg_op = 'INSERT' then
    if new.status = 'confirmed' then
      v_delta := new.total - new.paid_amount;
      if v_delta <> 0 then
        update public.customers
           set balance = balance + v_delta
         where id = new.customer_id
           and company_id = new.company_id;
      end if;
    end if;
    return new;
  end if;

  if old.status = 'draft' and new.status = 'confirmed' then
    v_delta := new.total - new.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance + v_delta
       where id = new.customer_id
         and company_id = new.company_id;
    end if;
  elsif old.status = 'confirmed' and new.status = 'cancelled' then
    v_delta := old.total - old.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance - v_delta
       where id = old.customer_id
         and company_id = old.company_id;
    end if;
  elsif old.status = 'confirmed' and new.status = 'confirmed'
        and new.paid_amount is distinct from old.paid_amount then
    -- The paid amount of a confirmed invoice was edited (the app writes
    -- paid_amount directly). What is owed moves by the opposite amount: paying
    -- more lowers the balance, correcting a payment back up raises it.
    v_delta := old.paid_amount - new.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance + v_delta
       where id = new.customer_id
         and company_id = new.company_id;
    end if;
  end if;

  return new;
end;
$$;

comment on function public.apply_sale_balance_change() is
  'Adjusts the customer balance when a sale is inserted as confirmed, confirmed
   from draft, or cancelled. Cancelling removes exactly what confirming added.';

drop trigger if exists trg_sales_apply_balance_change on public.sales;
drop trigger if exists trg_sales_apply_balance_insert on public.sales;

create trigger trg_sales_apply_balance_insert
after insert on public.sales
for each row
when (new.status = 'confirmed')
execute function public.apply_sale_balance_change();

create trigger trg_sales_apply_balance_change
after update on public.sales
for each row
when (old.status is distinct from new.status
      or (new.status = 'confirmed'
          and old.paid_amount is distinct from new.paid_amount))
execute function public.apply_sale_balance_change();


-- ----------------------------------------------------------------------------
-- 4) Reload the PostgREST schema cache
-- ----------------------------------------------------------------------------
notify pgrst, 'reload schema';

commit;

-- ============================================================================
-- End of migration
-- ============================================================================
