-- 202612210026_cash_reverse_source.sql
-- ٣ منطقها مختلف — cash_reverse_source(p_company_id uuid, p_source_type text, p_source_id uuid, p_reference text, p_actor uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.cash_reverse_source(p_company_id uuid, p_source_type text, p_source_id uuid, p_reference text, p_actor uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row          record;
  v_new_id       uuid;
  v_total        numeric(15,4) := 0;
  v_direction    text;
  v_category     uuid;
  v_actor        uuid := coalesce(p_actor, auth.uid());
  v_shift_id     uuid;
  v_row_shift    uuid;
  v_row_is_cash  boolean;
begin
  for v_row in
    select ct.id, ct.company_id, ct.account_id, ct.category_id, ct.direction,
           ct.amount, ct.reference, ct.transaction_date,
           ca.type as account_type
      from public.cash_transactions ct
      left join public.cash_accounts ca on ca.id = ct.account_id
     where ct.company_id  = p_company_id
       and ct.source_type = p_source_type
       and ct.source_id   = p_source_id
       and ct.reversed_by is null
       and ct.reversal_of is null
     order by ct.transaction_date, ct.created_at, ct.id
  loop
    -- Only a cash movement touches the drawer, so only a cash movement needs
    -- an open shift. A card refund reverses on the card account and stays out
    -- of the cash count entirely.
    v_row_is_cash := coalesce(v_row.account_type, 'cash') = 'cash';
    v_row_shift   := null;

    if v_row_is_cash then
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
      v_row_shift := v_shift_id;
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
      v_row_shift
    )
    returning id into v_new_id;

    update public.cash_transactions
       set reversed_by = v_new_id
     where id = v_row.id;

    v_total := v_total + v_row.amount;
  end loop;

  return v_total;
end;
$function$;

-- md5(prosrc) على الحي: 0dafd1b21e7ce048df5c1f965f3e038f
