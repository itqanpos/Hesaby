-- ============================================================================
-- Migration : 202612130055_sale_balance_snapshot_includes_adjustments.sql
-- Purpose   : Count customer balance adjustments in the balance snapshot frozen
--             on an invoice, and stop swallowing failures while computing it.
--
-- Why
--   `write_sale_balance_snapshot` fills `sales.previous_balance`,
--   `total_required`, `paid_at_sale` and `new_balance` when an invoice is
--   confirmed. It summed three things before the invoice date: confirmed
--   sales, customer payments, and credit-note returns. It did **not** count
--   `customer_balance_adjustments`, even though
--   `apply_customer_balance_adjustment` moves `customers.balance` by `+amount`.
--
--   The visible effect: for an invoice belonging to a customer with a
--   correction adjustment, the invoice screen and the receipt printed at sale
--   time show two different previous balances, and the difference equals that
--   customer's adjustment. The receipt uses the live balance and is right; the
--   frozen snapshot is wrong, so the same invoice carries two different numbers
--   depending on where it is printed. No customer data belongs in a migration
--   file; the affected rows are counted by the separate impact query.
--
-- What this does
--   1. Adds `compute_sale_balance_snapshot(sale_id)`: one place that defines
--      the four figures. The trigger and any backfill call the same function,
--      so they cannot drift apart.
--   2. Rewrites the trigger to use it.
--   3. Replaces the silent `exception when others then return new;` with a
--      handler that logs and continues. The sale still goes through: a cashier
--      who cannot close an invoice is worse than a missing snapshot. But it is
--      no longer silent — the failure is raised as a WARNING carrying the sale
--      id, the SQLSTATE and the message, so it shows up in the Postgres log
--      (Supabase → Logs → Postgres) and can be found after the fact.
--
-- What this does not do
--   * It does not rewrite existing snapshots. That is
--     `20261213_backfill_sale_balance_snapshots.sql`, run separately and
--     reviewed before it runs.
--   * It does not touch `customers.balance`, which is correct.
--
-- Safe to run more than once.
-- ============================================================================

begin;

create or replace function public.compute_sale_balance_snapshot(p_sale_id uuid)
returns table (
  previous_balance numeric,
  total_required numeric,
  paid_at_sale numeric,
  new_balance numeric
)
language sql
stable
security definer
set search_path = public
as $function$
  with s as (
    select * from public.sales where id = p_sale_id
  ),
  tz as (
    select coalesce(c.timezone, 'Africa/Cairo') as name
      from public.companies c, s
     where c.id = s.company_id
  ),
  prev as (
    select
      coalesce((
        select sum(x.total - x.paid_amount)
          from public.sales x
         where x.customer_id = s.customer_id
           and x.status = 'confirmed'
           and x.sale_date < s.sale_date
      ), 0)
      + coalesce((
        select -sum(p.amount)
          from public.customer_payments p
         where p.customer_id = s.customer_id
           and p.created_at < s.sale_date
      ), 0)
      + coalesce((
        select -sum(r.total)
          from public.sale_returns r
         where r.customer_id = s.customer_id
           and r.status = 'confirmed'
           and r.refund_method = 'credit_note'
           -- return_date is a `date`. Casting it to timestamptz uses the
           -- session timezone (UTC on Supabase), which puts a same-day return
           -- before an invoice made after local midnight. Anchor it to the
           -- company's timezone instead — the rule in
           -- docs/date-column-type-inconsistency.md.
           and (r.return_date::timestamp at time zone
                (select name from tz)) < s.sale_date
      ), 0)
      -- The adjustment moves the live balance by +amount
      -- (apply_customer_balance_adjustment), so it moves the snapshot the
      -- same way. Leaving it out is what put two different balances on the
      -- same invoice.
      + coalesce((
        select sum(a.amount)
          from public.customer_balance_adjustments a
         where a.customer_id = s.customer_id
           and a.company_id = s.company_id
           and a.created_at < s.sale_date
      ), 0) as v_prev
      from s
  ),
  paid as (
    select coalesce((
             select sum(sp.amount)
               from public.sale_payments sp
              where sp.sale_id = s.id
           ), 0) as v_paid
      from s
  )
  select
    prev.v_prev,
    prev.v_prev + s.total,
    case when paid.v_paid = 0 then coalesce(s.paid_amount, 0) else paid.v_paid end,
    prev.v_prev + s.total
      - case when paid.v_paid = 0 then coalesce(s.paid_amount, 0) else paid.v_paid end
    from s, prev, paid;
$function$;

comment on function public.compute_sale_balance_snapshot(uuid) is
  'The four balance figures frozen on an invoice: previous balance, required, '
  'paid at sale, and the resulting balance. Counts sales, payments, credit-note '
  'returns AND customer balance adjustments before the invoice date.';

create or replace function public.write_sale_balance_snapshot()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v record;
begin
  if new.status <> 'confirmed'
     or new.customer_id is null
     or new.balance_snapshot_at is not null then
    return new;
  end if;

  -- الفشل هنا مش بيمنع البيع: الكاشير اللي مش قادر يقفل فاتورة أسوأ بكتير من
  -- snapshot ناقص. بس مفيش صمت: التحذير بيتسجل في لوج Postgres بالـsale id
  -- والخطأ، فالرقم الناقص بيتلاقى بعدين بدل ما يضيع.
  begin
    select * into v from public.compute_sale_balance_snapshot(new.id);

    update public.sales
       set previous_balance = v.previous_balance,
           total_required = v.total_required,
           paid_at_sale = v.paid_at_sale,
           new_balance = v.new_balance,
           balance_snapshot_at = now()
     where id = new.id;
  exception when others then
    raise warning
      'write_sale_balance_snapshot: snapshot فشل للفاتورة % (SQLSTATE %): %',
      new.id, sqlstate, sqlerrm;
  end;

  return new;
end;
$function$;

-- Drop EVERY trigger on public.sales that calls the old function, whatever it
-- is called in this database. Dropping only the name from the repository would
-- leave a differently-named trigger alive, and two triggers writing two
-- different snapshots is worse than the bug we are fixing.
do $$
declare
  v_trigger text;
begin
  for v_trigger in
    select t.tgname
      from pg_trigger t
      join pg_proc p on p.oid = t.tgfoid
     where t.tgrelid = 'public.sales'::regclass
       and not t.tgisinternal
       and p.proname = 'write_sale_balance_snapshot'
  loop
    execute format('drop trigger %I on public.sales', v_trigger);
    raise notice 'dropped old balance-snapshot trigger %', v_trigger;
  end loop;
end $$;

create trigger trg_sales_balance_snapshot
after insert or update of status on public.sales
for each row
execute function public.write_sale_balance_snapshot();

-- The helper exists only for the trigger. It takes a sale id and returns that
-- customer's figures, so no client should be able to call it directly.
revoke all on function public.compute_sale_balance_snapshot(uuid) from public;
revoke all on function public.compute_sale_balance_snapshot(uuid) from anon;
revoke all on function public.compute_sale_balance_snapshot(uuid) from authenticated;
-- service_role bypasses RLS but still needs EXECUTE; nothing outside the
-- trigger calls this, so it loses the grant too. Re-grant deliberately if an
-- edge function ever needs it.
revoke all on function public.compute_sale_balance_snapshot(uuid) from service_role;

notify pgrst, 'reload schema';

commit;
