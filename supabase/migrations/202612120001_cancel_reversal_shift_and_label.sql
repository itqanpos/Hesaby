-- ----------------------------------------------------------------------------
-- Cancelling an invoice must not move money outside a shift, and the movement
-- must say what it is.
--
-- Two faults in cash_reverse_source (202612080003):
--   * it copied the original movement's category, so a cancelled invoice
--     showed up in the cash statement as «بيع نقدي» with a minus sign;
--   * it never set shift_id. The shift guard (202612080007) deliberately
--     exempts compensating movements, so the money left the drawer with no
--     shift open at all.
--
-- Owner's decision: a cancellation books into the shift the person has open
-- right now, and with no open shift it is refused exactly like a sale.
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
  v_row       record;
  v_new_id    uuid;
  v_total     numeric(15,4) := 0;
  v_direction text;
  v_category  uuid;
  v_actor     uuid := coalesce(p_actor, auth.uid());
  v_shift_id  uuid;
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
    -- The shift the person cancelling has open right now. Refused when there
    -- is none, with the same signal a sale gets, so the app shows the same
    -- «افتح وردية» message.
    if v_shift_id is null then
      v_shift_id := public.cash_open_shift_id(p_company_id, v_actor);
    end if;
    if v_shift_id is null then
      raise exception using
        errcode = 'P0001',
        message = 'shift_required',
        detail  = 'A cancellation was refused because the person cancelling has no open shift.',
        hint    = 'Open a shift first, then cancel the invoice.';
    end if;

    v_direction := case when v_row.direction = 'in' then 'out' else 'in' end;

    -- Say what the movement is, not what it undoes.
    v_category := public.cash_category_id(p_company_id, 'استرداد نقدي');
    if v_category is null then
      v_category := v_row.category_id;
    end if;

    insert into public.cash_transactions (
      company_id, account_id, category_id, direction, amount,
      source_type, source_id, reference, notes, recorded_by,
      reversal_of, transaction_date, shift_id
    ) values (
      v_row.company_id,
      v_row.account_id,
      v_category,
      v_direction,
      v_row.amount,
      p_source_type,
      p_source_id,
      p_reference,
      'عكس الحركة: ' || coalesce(v_row.reference, ''),
      v_actor,
      v_row.id,
      now(),
      v_shift_id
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
   marks the originals as reversed. The reversal books into the open shift of
   the person cancelling, under «استرداد نقدي», and is refused when that person
   has no shift open.';

revoke all on function public.cash_reverse_source(uuid, text, uuid, text, uuid)
  from anon, public;

-- ----------------------------------------------------------------------------
-- The guard no longer exempts compensating movements: they carry a shift now.
-- ----------------------------------------------------------------------------

create or replace function public.trg_cash_transactions_require_open_shift()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_account_type text;
  v_actor        uuid;
  v_shift_id     uuid;
  v_shift_day    date;
  v_today        date;
begin
  if new.shift_id is not null then
    return new;
  end if;

  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  if new.source_type not in ('sale', 'sale_return', 'manual') then
    return new;
  end if;

  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());
  v_today := (now() at time zone 'Africa/Cairo')::date;

  select s.id, coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is null then
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it has no open shift.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  if v_shift_day is not null and v_shift_day < v_today then
    raise exception using
      errcode = 'P0001',
      message = 'shift_previous_day_open',
      detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
      hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
  end if;

  new.shift_id := v_shift_id;
  return new;
end;
$$;
