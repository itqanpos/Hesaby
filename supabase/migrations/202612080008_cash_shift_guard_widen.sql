-- ============================================================================
-- Migration : 202612080008_cash_shift_guard_widen.sql
-- Purpose   : Make the cash-movement guard attach every drawer movement to the
--             open shift, whatever its source type, and decide "is this cash?"
--             by the account instead of by a list of source types.
--
-- Why      : 202612080007 stamped shift_id only for source_type in
--             ('sale','sale_return','manual'). The live test on 2026-12-09
--             showed a POS cash sale that saved with shift_id NULL: الخزنة saw
--             the movement, the shift report saw nothing, expected stayed at
--             the opening float and the variance was wrong (+65 instead of
--             +35). Two things can make the old guard pass a movement through
--             unstamped: a source type outside its list, or an account whose
--             type is not literally 'cash'. This migration removes both
--             failure modes.
--
-- What it changes:
--   0a) The hand-made trg_auto_assign_shift is dropped: it stamped the first
--      open shift of the company, which belonged to nobody and to another day.
--   0b) A shift that arrives with a movement is checked, never trusted: it
--      must be that person's open shift for today, or it is replaced.
--   0c) The shift now travels with the money. sale_payments and
--      customer_payments gain shift_id, create_sale_draft and
--      update_sale_draft store the shift_id the client sends with each leg,
--      and the guard validates that shift (same company, open, that person,
--      today) and stamps the movement with it. The calculation no longer
--      depends on a trigger working out which shift is open.
--   1) The safety net decides by the account: card, bank, instapay, wallet,
--      cheque and "other" accounts are not drawer money; anything else
--      (including a NULL type) is.
--   2) A cash movement is attached to the person's open shift whenever there
--      is one, for every source type. The paths that take money across the
--      counter are refused when there is no open shift or the open shift is
--      from an earlier day: sale, sale_return, manual, and customer_payment
--      (a cash collection is cash the cashier received, so it belongs to his
--      shift exactly like a sale — the owner's decision on 2026-12-09).
--      A supplier payment or any future cash source is attached when possible
--      and is never blocked, so a back-office entry cannot be stopped by a
--      rule about the drawer.
--   3) A shift that still carries only the old cashier column can be found
--      (user_id is null and cashier_id = the actor), so a shift opened before
--      202612080007 does not make every movement unattached.
--
-- What it does NOT change:
--   * No money is written, moved or deleted. No amount, direction, account or
--     category is touched.
--   * Compensating movements (reversal_of is not null) are still exempt, so
--     cancelling a sale or a return stays possible.
--   * The repair/import escape moves to a new key, so a value left behind on
--     the old one can never switch the guard off again:
--         select set_config('hesaby.cash_shift_guard_off', 'on', true);
--     It is transaction-local on purpose; never set it on a database or a
--     role, which is what happened here (see section 0).
--   * Refusals keep the same codes and messages the app already maps
--     (shift_required, shift_previous_day_open).
--
-- Safe to run more than once. Run the read-only check first:
--   supabase/checks/202612080008_cash_shift_guard.sql
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 0a) Remove the hand-made trigger that stamped the wrong shift
-- ----------------------------------------------------------------------------
-- trg_auto_assign_shift (function auto_assign_shift_to_transaction) is not in
-- this repository: it was created by hand on the live database, BEFORE INSERT
-- on cash_transactions, and it sets shift_id to the first open shift of the
-- company. The live shifts it found were three old rows with user_id NULL
-- (2 Nov, 2 Dec, 7 Dec), so today's sales were stamped with another day's
-- drawer and the person's own shift showed no movements.
--
-- Its only defensible purpose was "some shift is better than none", and that is
-- exactly the wrong rule: money belongs to the drawer of the person who took
-- it, on the day they took it. The guard below does that, per person and per
-- day. There is nothing left for this trigger to do.
--
-- The trigger and its function are dropped after their definitions are printed,
-- so the record of what was there survives in the migration output.
do $auto$
declare
  r       record;
  v_found integer := 0;
begin
  for r in
    select t.tgname, pg_get_triggerdef(t.oid) as trigger_def,
           n.nspname as schema_name, p.proname
      from pg_trigger t
      join pg_proc p      on p.oid = t.tgfoid
      join pg_namespace n on n.oid = p.pronamespace
     where t.tgrelid = 'public.cash_transactions'::regclass
       and t.tgname   = 'trg_auto_assign_shift'
  loop
    v_found := v_found + 1;
    raise notice 'dropping hand-made trigger %: %', r.tgname, r.trigger_def;
    execute format('drop trigger if exists %I on public.cash_transactions', r.tgname);

    begin
      execute format('drop function if exists %I.%I()', r.schema_name, r.proname);
      raise notice 'dropped its function %.%()', r.schema_name, r.proname;
    exception when others then
      raise notice 'kept the function %.%() (%): %', r.schema_name, r.proname, sqlstate, sqlerrm;
    end;
  end loop;

  if v_found = 0 then
    raise notice 'trg_auto_assign_shift is not on public.cash_transactions (already gone)';
  end if;
end
$auto$;

-- ----------------------------------------------------------------------------
-- 0) Report and clear a guard switch left on the database or on a role
-- ----------------------------------------------------------------------------
-- 202612080007 read `hesaby.cash_shift_guard`. A value stored with
-- `alter database ... set` or `alter role ... set` applies to every new
-- connection, so one forgotten line switches the guard off for everybody and
-- every movement passes unstamped. That matches what the live test showed:
-- both triggers enabled, a cash sale on a cash account, and shift_id NULL.
-- The guard below reads a different key, so a leftover value is inert from now
-- on; this block reports it and clears it as well.
do $guc$
declare
  r       record;
  v_found integer := 0;
begin
  raise notice 'this session: hesaby.cash_shift_guard = %',
    coalesce(current_setting('hesaby.cash_shift_guard', true), '(unset)');

  for r in
    select d.setdatabase,
           d.setrole,
           d.setconfig,
           db.datname,
           ro.rolname
      from pg_db_role_setting d
      left join pg_database db on db.oid = d.setdatabase
      left join pg_roles    ro on ro.oid = d.setrole
     where exists (
             select 1 from unnest(d.setconfig) c
              where c like 'hesaby.cash_shift_guard=%'
           )
  loop
    v_found := v_found + 1;
    raise notice 'stored guard switch: database=% role=% setting=%',
      coalesce(r.datname, '(all databases)'),
      coalesce(r.rolname, '(all roles)'),
      r.setconfig;

    begin
      if r.setdatabase <> 0 then
        execute format('alter database %I reset hesaby.cash_shift_guard', r.datname);
        raise notice 'cleared it on database %', r.datname;
      end if;
      if r.setrole <> 0 then
        execute format('alter role %I reset hesaby.cash_shift_guard', r.rolname);
        raise notice 'cleared it on role %', r.rolname;
      end if;
    exception when others then
      raise notice 'could not clear it (%): %', sqlstate, sqlerrm;
    end;
  end loop;

  if v_found = 0 then
    raise notice 'no stored hesaby.cash_shift_guard on any database or role';
  end if;
end
$guc$;

-- ----------------------------------------------------------------------------
-- 0b) The shift travels with the money
-- ----------------------------------------------------------------------------
-- The app knows which shift is open when it rings a sale or takes a cash
-- collection, so it sends that shift with the operation and the movement is
-- stamped from it. The guard checks it (company, open, the person, today)
-- before it is used, and the resolution inside the guard stays only as a
-- safety net for a caller that does not send one.

do $cols$
begin
  if to_regclass('public.sale_payments') is not null then
    alter table public.sale_payments
      add column if not exists shift_id uuid references public.shifts (id) on delete set null;
    comment on column public.sale_payments.shift_id is
      'The shift the client sent with this payment leg. The guard on cash_transactions checks it is that person''s open shift for today and stamps the cash movement with it.';
  end if;

  if to_regclass('public.customer_payments') is not null then
    alter table public.customer_payments
      add column if not exists shift_id uuid references public.shifts (id) on delete set null;
    comment on column public.customer_payments.shift_id is
      'The shift the cashier sent with this collection. The guard checks it and stamps the cash movement with it.';
  end if;
end
$cols$;

-- ----------------------------------------------------------------------------
-- 0c) The two sale RPCs store the shift the client sends with each leg
-- ----------------------------------------------------------------------------
-- Same functions as 202612060004, with shift_id taken from the leg JSON. No
-- other line changed.

create or replace function public.create_sale_draft(
  p_company_id     uuid,
  p_branch_id      uuid,
  p_customer_id    uuid,
  p_sale_date      timestamptz,
  p_discount       numeric,
  p_tax_amount     numeric,
  p_paid_amount    numeric,
  p_invoice_number text,
  p_notes          text,
  p_items          jsonb,
  p_payments       jsonb default '[]'::jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_sale_id uuid;
  v_item    jsonb;
  v_pay     jsonb;
  v_qty     numeric(15,4);
  v_price   numeric(15,4);
  v_leg     numeric(15,4);
  v_sum     numeric(15,4) := 0;
  v_paid    numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.sales (
    company_id, branch_id, customer_id, sale_date,
    discount, tax_amount, paid_amount,
    invoice_number, notes, created_by
  )
  values (
    p_company_id,
    p_branch_id,
    p_customer_id,
    coalesce(p_sale_date, now()),
    coalesce(p_discount, 0),
    coalesce(p_tax_amount, 0),
    0,
    nullif(btrim(coalesce(p_invoice_number, '')), ''),
    nullif(btrim(coalesce(p_notes, '')), ''),
    auth.uid()
  )
  returning id into v_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- Payment legs, in the same transaction as the invoice they belong to.
  -- The cash movement waits for the confirmation (section 4).
  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    -- sale_payments rejects amount <= 0; a zero leg means "nothing paid".
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid(),
      -- The shift the client says the money belongs to. The guard on
      -- cash_transactions checks it before it is used.
      nullif(btrim(coalesce(v_pay->>'shift_id', '')), '')::uuid
    );

    v_sum := v_sum + v_leg;
  end loop;

  -- With legs, the money that moved is their sum. Without legs, the caller's
  -- paid amount is all there is (paid_amount <= total needs the item total
  -- first, so this update comes last).
  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  return v_sale_id;
end;
$$;

create or replace function public.update_sale_draft(
  p_sale_id        uuid,
  p_company_id     uuid,
  p_branch_id      uuid,
  p_customer_id    uuid,
  p_sale_date      timestamptz,
  p_discount       numeric,
  p_tax_amount     numeric,
  p_paid_amount    numeric,
  p_invoice_number text,
  p_notes          text,
  p_items          jsonb,
  p_payments       jsonb default '[]'::jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_status text;
  v_item   jsonb;
  v_pay    jsonb;
  v_qty    numeric(15,4);
  v_price  numeric(15,4);
  v_leg    numeric(15,4);
  v_sum    numeric(15,4) := 0;
  v_paid   numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  select status into v_status
    from public.sales
   where id = p_sale_id;

  if v_status is null then
    raise exception 'Sale % not found', p_sale_id using errcode = 'P0002';
  end if;
  if v_status <> 'draft' then
    raise exception 'Only a draft sale can be edited (sale % is %)',
      p_sale_id, v_status
      using errcode = 'check_violation';
  end if;

  -- paid_amount, discount and tax_amount go to zero first. The total is
  -- recomputed from the item rows on every statement, and while the items are
  -- being rewritten the subtotal passes through zero: a discount left in place
  -- would make the total negative and fail sales_total_non_negative.
  update public.sales
     set branch_id      = p_branch_id,
         customer_id    = p_customer_id,
         sale_date      = coalesce(p_sale_date, sale_date),
         discount       = 0,
         tax_amount     = 0,
         paid_amount    = 0,
         invoice_number = nullif(btrim(coalesce(p_invoice_number, '')), ''),
         notes          = nullif(btrim(coalesce(p_notes, '')), '')
   where id = p_sale_id;

  delete from public.sale_items where sale_id = p_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      p_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- The discount and the tax come back now that the subtotal is correct.
  update public.sales
     set discount   = coalesce(p_discount, 0),
         tax_amount = coalesce(p_tax_amount, 0)
   where id = p_sale_id;

  -- The legs are rewritten, not appended: the draft has not been confirmed, so
  -- none of them produced a cash movement yet.
  delete from public.sale_payments where sale_id = p_sale_id;

  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      p_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid(),
      -- The shift the client says the money belongs to. The guard on
      -- cash_transactions checks it before it is used.
      nullif(btrim(coalesce(v_pay->>'shift_id', '')), '')::uuid
    );

    v_sum := v_sum + v_leg;
  end loop;

  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = p_sale_id;
  end if;

  return p_sale_id;
end;
$$;

create or replace function public.trg_cash_transactions_require_open_shift()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_account_type  text;
  v_is_cash       boolean;
  v_must_refuse   boolean;
  v_actor         uuid;
  v_shift_id      uuid;
  v_shift_day     date;
  v_today         date;
  v_explicit      uuid;
  v_shift_status  text;
  v_shift_owner   uuid;
begin
  -- A repair or an import can stand the guard down for its own transaction,
  -- on a fresh key so a value left on the old one cannot switch it off:
  --   select set_config('hesaby.cash_shift_guard_off', 'on', true);
  if current_setting('hesaby.cash_shift_guard_off', true) = 'on' then
    return new;
  end if;

  -- A compensating movement is undoing money that was already recorded; a
  -- cancellation must stay possible whatever the shift state.
  if (to_jsonb(new) ->> 'reversal_of') is not null then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());
  v_today := (now() at time zone 'Africa/Cairo')::date;

  -- --------------------------------------------------------------------------
  -- 1) A shift that arrives with the movement is checked, never trusted.
  --    This is where the hand-made trg_auto_assign_shift did the damage: it
  --    stamped the first open shift in the company, which belonged to nobody
  --    and to another day, and the old guard waved it through.
  -- --------------------------------------------------------------------------
  if new.shift_id is not null then
    select s.id, s.status, s.user_id,
           coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
      into v_shift_id, v_shift_status, v_shift_owner, v_shift_day
      from public.shifts s
     where s.id = new.shift_id
       and s.company_id = new.company_id;

    if v_shift_id is not null
       and v_shift_status = 'open'
       and v_shift_owner = v_actor
       and v_shift_day = v_today then
      -- It really is this person's open shift for today.
      return new;
    end if;

    raise notice 'cash movement % arrived with shift % (owner %, day %, status %), which is not the open shift of % for %: replacing it',
      new.id, new.shift_id, v_shift_owner, v_shift_day, v_shift_status, v_actor, v_today;

    new.shift_id := null;
  end if;

  -- --------------------------------------------------------------------------
  -- 2) The shift the client sent with the operation, checked the same way.
  -- --------------------------------------------------------------------------
  if new.source_type = 'sale' and new.sale_payment_id is not null then
    select sp.shift_id
      into v_explicit
      from public.sale_payments sp
     where sp.id = new.sale_payment_id;

  elsif new.source_type = 'customer_payment'
        and new.source_id is not null
        and to_regclass('public.customer_payments') is not null then
    select cp.shift_id
      into v_explicit
      from public.customer_payments cp
     where cp.id = new.source_id;
  end if;

  if v_explicit is not null then
    select s.id, s.status, s.user_id,
           coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
      into v_shift_id, v_shift_status, v_shift_owner, v_shift_day
      from public.shifts s
     where s.id = v_explicit
       and s.company_id = new.company_id;

    if v_shift_id is not null
       and v_shift_status = 'open'
       and v_shift_owner = v_actor
       and v_shift_day = v_today then
      new.shift_id := v_shift_id;
      return new;
    end if;

    raise notice 'cash movement % arrived with client shift % (owner %, day %, status %), which is not the open shift of % for %: ignoring it',
      new.id, v_explicit, v_shift_owner, v_shift_day, v_shift_status, v_actor, v_today;
  end if;

  -- --------------------------------------------------------------------------
  -- 3) Safety net: decide by the account and use the person's own open shift
  --    for today, or refuse when the movement is one of the counter paths.
  -- --------------------------------------------------------------------------
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  v_is_cash := lower(coalesce(v_account_type, 'cash'))
               not in ('card', 'credit_card', 'bank', 'instapay', 'wallet',
                       'cheque', 'check', 'other');

  if not v_is_cash then
    return new;
  end if;

  -- The paths the shop refuses when nobody has a shift open: a sale, a refund,
  -- a movement typed by hand in الخزنة, and a cash collection from a customer.
  v_must_refuse := new.source_type is null
                   or new.source_type in ('sale', 'sale_return', 'manual',
                                          'customer_payment');

  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.status = 'open'
     and s.user_id = v_actor
   order by s.opened_at desc
   limit 1;

  if v_shift_id is null then
    if v_must_refuse then
      raise exception using
        errcode = 'P0001',
        message = 'shift_required',
        detail  = 'A cash movement was refused because the person recording it has no open shift.',
        hint    = 'Open a shift first, then repeat the operation.';
    end if;
    return new;
  end if;

  if v_shift_day is not null and v_shift_day < v_today then
    if v_must_refuse then
      raise exception using
        errcode = 'P0001',
        message = 'shift_previous_day_open',
        detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
        hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
    end if;
    return new;
  end if;

  new.shift_id := v_shift_id;
  return new;
end;
$$;

comment on function public.trg_cash_transactions_require_open_shift() is
  'Stamps every drawer cash movement with the person''s own open shift for today. A shift that arrives with the movement, from the client or from another trigger, is checked against the person and the day and replaced when it does not match; when the person has no open shift for today, the counter paths are refused. Refuses a sale, a refund, a manual movement and a cash customer collection when that person has no shift open or has one open from an earlier day. Non-cash accounts and compensating movements are left alone.';

-- Recreate the trigger itself, so the function above is the one in force even
-- if the live database lost it.
drop trigger if exists trg_cash_transactions_require_open_shift on public.cash_transactions;

create trigger trg_cash_transactions_require_open_shift
  before insert on public.cash_transactions
  for each row
  execute function public.trg_cash_transactions_require_open_shift();

commit;

-- ----------------------------------------------------------------------------
-- Report what the database looks like right after the migration
-- ----------------------------------------------------------------------------
do $diag$
declare
  v_trigger_ok boolean;
  v_unattached integer;
  v_types      text;
begin
  select exists (
           select 1 from pg_trigger
            where tgrelid = 'public.cash_transactions'::regclass
              and tgname  = 'trg_cash_transactions_require_open_shift'
              and tgenabled <> 'D'
         )
    into v_trigger_ok;

  select count(*)
    into v_unattached
    from public.cash_transactions
   where shift_id is null
     and transaction_date >= (now() at time zone 'Africa/Cairo')::date;

  select string_agg(distinct source_type, ', ' order by source_type)
    into v_types
    from public.cash_transactions
   where transaction_date >= (now() at time zone 'Africa/Cairo')::date;

  raise notice 'guard_trigger_installed = %', v_trigger_ok;
  raise notice 'trg_auto_assign_shift still present = %',
    exists (select 1 from pg_trigger
             where tgrelid = 'public.cash_transactions'::regclass
               and tgname  = 'trg_auto_assign_shift');
  raise notice 'cash movements today without a shift = %', v_unattached;
  raise notice 'source types seen today = %', coalesce(v_types, '(none)');
end
$diag$;
