-- ============================================================================
-- rollback: 202612252800_gl_opening_backfill.sql
--
--   * بيرجّع `_seed_main_treasury` لتعريفها الحي (بدون ربط القيد).
--   * بيفكّ ربط حركات الافتتاحي اللي الملف ده ربطها، وبيمسح القيود اللي
--     أنشأها هو بس (المسجّلة في `gl_opening_backfill_20261225`).
--     أي قيد افتتاحي اتعمل من شاشة «الأرصدة الافتتاحية» **مش بيتلمس**.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public._seed_main_treasury(p_company_id uuid, p_amount numeric, p_notes text DEFAULT 'رصيد افتتاحي'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_main uuid;
  v_account uuid;
  v_ref uuid := gen_random_uuid();
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;

  v_main := public._custody_main_treasury(p_company_id);

  -- حساب الخزنة الرئيسية نفسها، مش «أول حساب نشط في الشركة»: الأول كان
  -- ممكن يقع على حساب عهدة مندوب لو اتخلق قبلها.
  select t.cash_account_id into v_account
    from public.treasuries t where t.id = v_main;
  if v_account is null then
    raise exception 'Main treasury % has no cash account', v_main;
  end if;

  -- The opening balance of the main treasury is seeded once in the life of a
  -- company, before any shift exists to hold it. The guard is stood down for
  -- this transaction only (is_local = true), which is the accountant's rule:
  -- the opening balance is allowed without a shift, everything after it is not.
  perform public.hesaby_guard_mark('cash_shift_guard');

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account, v_main, 'in', p_amount,
     'opening', v_ref::text, p_notes, auth.uid(), now());

  return jsonb_build_object('reference', v_ref, 'amount', p_amount,
                             'treasury_id', v_main);
end $function$
;

-- (٢) رجوع الترحيل
do $do$
declare
  r record;
begin
  if to_regclass('public.gl_opening_backfill_20261225') is null then
    return;
  end if;

  for r in select entry_id, cash_transaction_id from public.gl_opening_backfill_20261225 loop
    delete from public.gl_journal_lines where entry_id = r.entry_id;
    delete from public.gl_journal_entries where id = r.entry_id;
    update public.cash_transactions set source_id = null where id = r.cash_transaction_id;
  end loop;

  delete from public.gl_opening_backfill_20261225;
end;
$do$;

commit;
