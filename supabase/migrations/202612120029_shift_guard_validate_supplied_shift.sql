-- 202612120029_shift_guard_validate_supplied_shift.sql
--
-- حارس الوردية كان بيقبل أي `shift_id` جاي من العميل ويرجع على طول
-- (`if new.shift_id is not null then return new; end if;`) — يعني أي مسار
-- بيبعت وردية بيعدّي من غير أي فحص: وردية شركة تانية، وردية مقفولة، وردية
-- شخص تاني، وردية يوم فات.
--
-- التعديل: لو الوردية جاية من العميل، بنتأكد إنها:
--   * موجودة،
--   * نفس الشركة،
--   * نفس الشخص اللي بيسجّل الحركة (recorded_by أو auth.uid())،
--   * مفتوحة (status = 'open')،
--   * ومش من يوم سابق.
-- وأي واحدة تفشل بترجع نفس رسائل الرفض الموجودة (`shift_required` /
-- `shift_previous_day_open`) اللي التطبيق بيعرف يتعامل معاها.
--
-- المسار اللي مش بيبعت وردية (زي create_offline_sale) زي ما هو: بندوّر على
-- وردية الشخص المفتوحة وبنربطها.
--
-- الأساس: نسخة 202612120012 (وهي نفس شكل production). التغيير في فرع
-- `new.shift_id is not null` بس.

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
  v_actor := coalesce(new.recorded_by, auth.uid());
  v_today := (now() at time zone 'Africa/Cairo')::date;

  -- الوردية جاية من العميل: بنفحصها بدل ما نصدّقها.
  if new.shift_id is not null then
    select s.id,
           coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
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

  -- A repair or an import stands the guard down for its own transaction.
  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- Only the drawer. A card, bank or InstaPay movement is recorded on its own
  -- account and is not counted against a shift.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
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
