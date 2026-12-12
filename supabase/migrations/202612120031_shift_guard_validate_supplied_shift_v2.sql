-- ============================================================================
-- 202612120031_shift_guard_validate_supplied_shift_v2.sql
--
-- الأساس: 202612120029_shift_guard_validate_supplied_shift.sql (على main).
-- التغيير الوحيد عن النسخة دي: ترتيب الفحوصات + توقيت الشركة.
--
--   1) `hesaby.cash_shift_guard = 'off'` بقى أول سطر في الدالة، قبل أي فحص.
--      قبل كده كان بعد فحص الوردية الجاية من العميل، فأي إصلاح أو import
--      بيبعت `shift_id` مكانش يقدر يوقف الحارس.
--   2) استثناء الحسابات غير النقدية (بطاقة / بنك / إنستاباي) بقى قبل فحص
--      الوردية. الحركة دي مش بتلمس الدرج، فمينفعش تترفض بسبب وردية.
--   3) `v_today` بقى من `companies.timezone` (fallback 'Africa/Cairo') بدل
--      ما يكون متثبت على القاهرة — زي تقارير الأرباح.
--
-- منطق الوردية الجاية من العميل زي ما هو: لازم تكون موجودة، نفس الشركة،
-- صاحبها هو اللي بيسجّل (`recorded_by` أو `auth.uid()`)، `status='open'`،
-- ومش من يوم سابق. والمسار اللي مش بيبعت وردية بيدوّر على وردية صاحبه
-- المفتوحة ويربطها — زي الأول بالحرف.
--
-- مفيش تغيير في أي جدول أو داتا. create or replace، idempotent.
-- ============================================================================

create or replace function public.trg_cash_transactions_require_open_shift()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_account_type text;
  v_actor        uuid;
  v_shift_id     uuid;
  v_shift_day    date;
  v_today        date;
  v_tz           text;
begin
  -- 1) إصلاح أو import بيوقف الحارس لنفس الـtransaction. الأول خالص، قبل أي فحص.
  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- 2) الدرج بس. حركة بطاقة أو بنك أو إنستاباي مش بتتحسب على وردية أصلاً،
  --    فمينفعش تترفض بسبب وردية ناقصة أو قديمة.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = new.company_id;
  v_tz    := coalesce(v_tz, 'Africa/Cairo');
  v_today := (now() at time zone v_tz)::date;

  -- 3) الوردية جاية من العميل: بنفحصها بدل ما نصدّقها.
  if new.shift_id is not null then
    select s.id,
           coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
      into v_shift_id, v_shift_day
      from public.shifts s
     where s.id = new.shift_id
       and s.company_id = new.company_id
       and s.user_id = v_actor
       and s.status = 'open';

    if v_shift_id is null then
      raise exception using
        errcode = 'P0001',
        message = 'shift_required',
        detail  = 'A cash movement sent a shift that is not this person''s open shift in this company.',
        hint    = 'Open a shift first, then repeat the operation.';
    end if;

    if v_shift_day is not null and v_shift_day < v_today then
      raise exception using
        errcode = 'P0001',
        message = 'shift_previous_day_open',
        detail  = format('The shift sent belongs to %s, which is before today (%s).', v_shift_day, v_today),
        hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
    end if;

    return new;
  end if;

  -- 4) مفيش وردية في الطلب: نربط وردية صاحب الحركة المفتوحة.
  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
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
$function$;

comment on function public.trg_cash_transactions_require_open_shift() is
  'BEFORE INSERT on cash_transactions: cash movements need an open shift of the
   person recording them, whether the shift is supplied by the caller (validated:
   exists, same company, same actor, open, not a previous day) or found from the
   actor''s open shift. Non-cash accounts and hesaby.cash_shift_guard = off pass.';
