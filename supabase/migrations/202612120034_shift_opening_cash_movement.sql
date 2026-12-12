-- ============================================================================
-- 202612120034_shift_opening_cash_movement.sql
--
-- المشكلة: الرصيد الافتتاحي للوردية كان بيتسجل على صف الوردية بس
-- (`shifts.opening_balance` / `opening_float`)، ومش بيدخل حساب الخزنة كحركة.
-- يعني الدرج فيه فلوس مش موجودة في الحساب، والإقفال بيجمع الافتتاحي مرة من
-- العمود ومرة مش موجود في الحركات — فالفرق بيطلع غلط (مثال حقيقي: افتتاحي
-- 100، معدود 647، متوقع 100، فرق +547).
--
-- الحل (الحل الأول اللي اتقرر):
--   1) تريجر AFTER INSERT على `shifts` بيكتب حركة كاش حقيقية للافتتاحي:
--      `source_type='shift_opening'`، اتجاه `in`، المبلغ =
--      `coalesce(opening_float, opening_balance, 0)`، `shift_id` = الوردية،
--      والحساب = حساب الكاش الافتراضي للشركة.
--      * المبلغ صفر → مفيش حركة.
--      * مفيش حساب كاش → الوردية بتتفتح عادي مع تحذير، مش رفض.
--      * أي فشل تاني في كتابة الحركة → تحذير، والوردية تتفتح برضه.
--   2) `close_shift_with_count`: لو الوردية عندها حركة `shift_opening`،
--      المتوقع = مجموع الحركات بس (الافتتاحي داخل فيها). لو مش عندها
--      (وردية قديمة أو مفتوحة قبل التنفيذ)، المتوقع = الافتتاحي + الحركات
--      زي الأول بالحرف. مفيش تدخل يدوي على أي وردية مفتوحة.
--
-- الترتيب: التريجر بيشتغل بعد إنشاء الوردية، فصف الوردية موجود ومفتوح
-- وبتاع نفس الشخص — يعني حارس الوردية (`trg_cash_transactions_require_open_shift`)
-- بيعدّي الحركة عادي. الـ`recorded_by` بيتحط من `shifts.user_id` عشان
-- يطابق صاحب الوردية اللي الحارس بيتأكد منه.
--
-- مفيش تغيير في أي داتا موجودة، ومفيش أي حركة بأثر رجعي.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 0) السماح بنوع مصدر جديد: `shift_opening`
--    القيد الحالي (`cash_transactions_source_type_valid`) بيسمح بـ'opening'
--    لكن مش 'shift_opening'. بنوسّعه بقيمته القديمة + القيمة الجديدة، من غير
--    ما نشيل أي قيمة موجودة.
-- ----------------------------------------------------------------------------
alter table public.cash_transactions
  drop constraint if exists cash_transactions_source_type_valid;

alter table public.cash_transactions
  add constraint cash_transactions_source_type_valid
  check (source_type = any (array[
    'sale', 'sale_return', 'purchase', 'purchase_return',
    'customer_payment', 'customer_refund', 'supplier_payment', 'supplier_refund',
    'expense', 'salary', 'advance', 'transfer',
    'opening', 'shift_opening',
    'manual', 'custody_transfer_in', 'custody_transfer_out'
  ]));


-- ----------------------------------------------------------------------------
-- 1) حركة الافتتاحي
-- ----------------------------------------------------------------------------
create or replace function public.trg_shift_opening_cash()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_amount  numeric(15,4);
  v_account uuid;
  v_actor   uuid;
begin
  v_amount := coalesce(new.opening_float, new.opening_balance, 0);

  if coalesce(v_amount, 0) = 0 then
    return null;
  end if;

  -- الكاش بس: الدالة دي مش بتنشئ درج، وبترجّع null لو مفيش حساب كاش.
  v_account := public.cash_ensure_account(new.company_id, 'cash');
  if v_account is null then
    raise warning 'shift % opened with an opening float but company % has no cash account; no opening movement written',
      new.id, new.company_id;
    return null;
  end if;

  v_actor := coalesce(new.user_id, new.cashier_id, auth.uid());

  begin
    insert into public.cash_transactions (
      company_id, branch_id, account_id, direction, amount,
      source_type, source_id, reference, notes, recorded_by,
      transaction_date, shift_id
    ) values (
      new.company_id,
      new.branch_id,
      v_account,
      'in',
      v_amount,
      'shift_opening',
      new.id,
      'رصيد افتتاحي للوردية',
      'رصيد افتتاحي',
      v_actor,
      coalesce(new.opened_at, now()),
      new.id
    );
  exception when others then
    -- فتح الوردية أهم من الحركة: بنسجّل تحذير ونسيبه يفتح.
    raise warning 'shift % opened but the opening cash movement failed: % (%)', new.id, sqlerrm, sqlstate;
  end;

  return null;
end;
$function$;

comment on function public.trg_shift_opening_cash() is
  'AFTER INSERT on shifts: writes the opening float into the company cash
   account as a shift_opening cash movement tied to the new shift, so the
   drawer and the ledger start from the same number.';

drop trigger if exists aa_shift_opening_cash on public.shifts;

create trigger aa_shift_opening_cash
after insert on public.shifts
for each row
execute function public.trg_shift_opening_cash();


-- ----------------------------------------------------------------------------
-- 2) الإقفال: الحركات بس لو الافتتاحي بقى حركة، وإلا الأساس القديم
-- ----------------------------------------------------------------------------
create or replace function public.close_shift_with_count(p_shift_id uuid, p_counted_cash numeric, p_notes text default null::text)
returns shifts
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_shift       public.shifts;
  v_movement    numeric;
  v_expected    numeric;
  v_has_opening boolean;
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  if v_shift.status <> 'open' then
    raise exception using errcode = 'P0001', message = 'shift_already_closed';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception using errcode = 'P0001', message = 'counted_cash_required';
  end if;

  -- اللي بيتعد في الدرج هو حركات حسابات الكاش. بطاقة أو بنك أو إنستاباي
  -- مش موجودين في الدرج، فمش بيدخلوا في المتوقع.
  select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
    into v_movement
    from public.cash_transactions ct
    join public.cash_accounts ca on ca.id = ct.account_id
   where ct.shift_id = p_shift_id
     and ca.type     = 'cash';

  -- الوردية اللي ليها حركة افتتاحي: الافتتاحي داخل في الحركات خلاص.
  -- الوردية اللي ملهاش (قديمة، أو مفتوحة قبل ما التريجر يتنفذ): الأساس القديم.
  select exists (
    select 1 from public.cash_transactions ct
     where ct.shift_id = p_shift_id
       and ct.source_type = 'shift_opening'
  ) into v_has_opening;

  if v_has_opening then
    v_expected := v_movement;
  else
    v_expected := coalesce(v_shift.opening_float, v_shift.opening_balance, 0) + v_movement;
  end if;

  update public.shifts
     set status                  = 'closed',
         closed_at               = now(),
         opening_float           = coalesce(v_shift.opening_float, v_shift.opening_balance, 0),
         counted_cash            = p_counted_cash,
         expected_closing_balance = v_expected,
         actual_closing_balance  = p_counted_cash,
         variance                = p_counted_cash - v_expected,
         notes                   = coalesce(p_notes, v_shift.notes)
   where id = p_shift_id
  returning * into v_shift;

  return v_shift;
end;
$function$;

comment on function public.close_shift_with_count(uuid, numeric, text) is
  'Closes a shift with counted cash. Expected = the shift''s cash-account
   movements when the shift has a shift_opening movement (the float is inside
   them); otherwise the legacy expected = opening + movements.';
