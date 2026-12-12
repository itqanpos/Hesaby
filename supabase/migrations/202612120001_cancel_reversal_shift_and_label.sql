-- ----------------------------------------------------------------------------
-- Cancelling an invoice must not move money outside a shift, and the movement
-- must say what it is.
--
-- Two faults in cash_reverse_source (202612080003):
--   * it copied the original movement's category, so a cancelled invoice
--     showed up in the cash statement as «بيع نقدي» with a minus sign;
--   * it never set shift_id, so the money left the drawer outside any shift
--     and the shift page could say «لا توجد وردية مفتوحة» while money moved.
--
-- The compensating movement now carries the same shift as the movement it
-- reverses, and the refund category instead of the sale's category.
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
begin
  for v_row in
    select id, company_id, account_id, category_id, direction, amount,
           reference, transaction_date, shift_id
      from public.cash_transactions
     where company_id  = p_company_id
       and source_type = p_source_type
       and source_id   = p_source_id
       and reversed_by is null
       and reversal_of is null
     order by transaction_date, created_at, id
  loop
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
      coalesce(p_actor, auth.uid()),
      v_row.id,
      now(),
      -- The money went into that drawer, so it comes back out of the same
      -- shift. Null only when the original movement had no shift either.
      v_row.shift_id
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
   marks the originals as reversed. The reversal keeps the shift of the
   movement it reverses and is filed under the refund category.';
