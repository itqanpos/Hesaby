-- ============================================================================
-- Migration : 202612080006_cash_sale_requires_open_shift.sql
-- Purpose   : A cash sale and a cash refund belong to a shift.
--
-- The shop decided one rule: cash moves only inside an open shift. Before
-- this migration the app wrote a cash movement for any confirmed cash sale
-- whatever the shift state, with cash_transactions.shift_id left NULL, so
-- الخزنة and the shift report could disagree about the same money and a
-- shift could be closed against a drawer that kept growing afterwards.
--
-- This migration adds one guard, at the single place every cash movement
-- passes through: an INSERT on cash_transactions.
--   * source_type = 'sale' or 'sale_return' and the account is the cash
--     drawer and the row carries no shift  ->  the movement is stamped with
--     the company's open shift, or refused when there is none.
--   * Everything else is untouched: card and bank money, manual entries,
--     transfers, and compensating movements written by a cancellation.
--
-- Refusing means the whole transaction rolls back: a cash sale that cannot
-- join a shift is not saved, rather than saved without its money.
--
-- No existing row is read, rewritten or deleted. Nothing here changes a
-- number that is already on the screen.
--
-- Run supabase/checks/202612080006_cash_sale_requires_open_shift.sql first:
-- it is read-only and shows the shifts that are open now, and how many
-- historical cash movements have no shift.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Which shift is open for a company right now
-- ----------------------------------------------------------------------------

create or replace function public.cash_open_shift_id(p_company_id uuid)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select s.id
    from public.shifts s
   where s.company_id = p_company_id
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;
$$;

comment on function public.cash_open_shift_id(uuid) is
  'The id of the company''s currently open shift, or NULL when no shift is open.';

revoke all on function public.cash_open_shift_id(uuid) from anon, public;
grant execute on function public.cash_open_shift_id(uuid) to authenticated;


-- ----------------------------------------------------------------------------
-- 2) The guard itself
-- ----------------------------------------------------------------------------
-- A repair or an import that must write historical cash movements on purpose
-- can stand down for its own transaction:
--     select set_config('hesaby.cash_shift_guard', 'off', true);
-- It is reset automatically when that transaction ends.

create or replace function public.trg_cash_transactions_require_open_shift()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_account_type text;
  v_shift_id     uuid;
begin
  if new.shift_id is not null then
    return new;
  end if;

  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- Only the two paths that are a shop transaction: a sale's money and a
  -- refund. Manual entries, transfers and anything else keep working.
  if new.source_type not in ('sale', 'sale_return') then
    return new;
  end if;

  -- A compensating movement is undoing money that was already recorded; it
  -- must stay possible outside a shift, so a cancellation is never blocked.
  if (to_jsonb(new) ->> 'reversal_of') is not null then
    return new;
  end if;

  -- Only the cash drawer needs a shift; card and bank money never touch it.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_shift_id := public.cash_open_shift_id(new.company_id);

  if v_shift_id is null then
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because no shift is open for this company.',
      hint    = 'Open a shift first (الخزنة ← فتح وردية), then repeat the operation.';
  end if;

  new.shift_id := v_shift_id;
  return new;
end;
$$;

comment on function public.trg_cash_transactions_require_open_shift() is
  'Stamps the open shift on a cash movement produced by a sale or a refund, and refuses that movement when no shift is open.';

drop trigger if exists trg_cash_transactions_require_open_shift on public.cash_transactions;

create trigger trg_cash_transactions_require_open_shift
  before insert on public.cash_transactions
  for each row
  execute function public.trg_cash_transactions_require_open_shift();

comment on trigger trg_cash_transactions_require_open_shift on public.cash_transactions is
  'Cash sales and cash refunds require an open shift; the movement is stamped with it.';
