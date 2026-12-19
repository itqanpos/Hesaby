-- ============================================================================
-- 202612191200_shift_optional_auto_open.sql
--
-- قرار محمد (19 ديسمبر): الوردية **مش شرط للبيع**.
--
--   * بيع كاش ومفيش وردية مفتوحة → البيع بيمشي، والحركة النقدية بتفتح وردية
--     للكاشير تلقائيًا وبتتربط بيها. الكاش ما بيتوهش، والدرج بيتقفل ويتطابق
--     زي العادة.
--   * وردية مفتوحة من يوم سابق → البيع بيمشي كمان، والحركة بتتربط بنفس
--     الوردية (مفيش وردية تانية بتتفتح — الفهرس الفريد بيمنع أصلاً)، والشاشة
--     بتعرض تنبيه فيه زرار قفل الوردية. القفل نفسه زي ما هو: المعدود والفرق.
--   * الإعداد الجديد `company_settings.require_shift_close` («إلزام إغلاق
--     الوردية») بيرجّع سلوك النهاردة بالحرف: مفيش حركة كاش من غير وردية
--     مفتوحة النهاردة. **الافتراضي: مقفول.**
--
-- التغيير في دالة الحارس بس (`trg_cash_transactions_require_open_shift`) +
-- عمود واحد nullable/default على `company_settings`. مفيش لمس لداتا،
-- ومفيش drop — كل حاجة idempotent.
-- ============================================================================

-- 1) إعداد الشركة: إلزام إغلاق الوردية. الافتراضي مقفول.
alter table public.company_settings
  add column if not exists require_shift_close boolean not null default false;

comment on column public.company_settings.require_shift_close is
  'لما يتشغّل: أي حركة كاش بتحتاج وردية مفتوحة النهاردة (سلوك قبل 19 ديسمبر). لما يكون مقفول (الافتراضي): الحركة بتفتح وردية تلقائيًا لو مفيش وردية، وبتتربط بالوردية المفتوحة حتى لو من يوم سابق.';

-- 2) الحارس.
create or replace function public.trg_cash_transactions_require_open_shift()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_account_type   text;
  v_actor          uuid;
  v_shift_id       uuid;
  v_shift_day      date;
  v_today          date;
  v_tz             text;
  v_require_close  boolean := false;
  v_cashier_id     uuid;
begin
  -- 1) إصلاح أو import بيوقف الحارس لنفس الـtransaction. الأول خالص، قبل أي فحص.
  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- 2) الدرج بس. حركة بطاقة أو بنك أو إنستاباي مش بتتحسب على وردية أصلاً.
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

  -- 3) إعداد الشركة: إلزام إغلاق الوردية. مفيش صف إعدادات = مقفول (الافتراضي).
  select coalesce(cs.require_shift_close, false)
    into v_require_close
    from public.company_settings cs
   where cs.company_id = new.company_id;
  v_require_close := coalesce(v_require_close, false);

  -- 4) الوردية جاية من العميل: بنفحصها بدل ما نصدّقها.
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
      -- وردية مش بتاعته أو مش مفتوحة: في الوضع المشدّد دي غلطة، وفي الوضع
      -- المرن بنتجاهلها ونربط الوردية الصح بنفسنا تحت.
      if v_require_close then
        raise exception using
          errcode = 'P0001',
          message = 'shift_required',
          detail  = 'A cash movement sent a shift that is not this person''s open shift in this company.',
          hint    = 'Open a shift first, then repeat the operation.';
      end if;
      new.shift_id := null;
    elsif v_shift_day is not null and v_shift_day < v_today then
      if v_require_close then
        raise exception using
          errcode = 'P0001',
          message = 'shift_previous_day_open',
          detail  = format('The shift sent belongs to %s, which is before today (%s).', v_shift_day, v_today),
          hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
      end if;
      -- مرن: الحركة بتتربط بنفس الوردية القديمة، والتنبيه في الشاشة بيقفلها.
      return new;
    else
      return new;
    end if;
  end if;

  -- 5) مفيش وردية صالحة في الطلب: نربط وردية صاحب الحركة المفتوحة.
  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is not null then
    if v_shift_day is not null and v_shift_day < v_today and v_require_close then
      raise exception using
        errcode = 'P0001',
        message = 'shift_previous_day_open',
        detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
        hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
    end if;
    new.shift_id := v_shift_id;
    return new;
  end if;

  -- 6) مفيش وردية خالص.
  if v_require_close then
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it has no open shift.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  -- 7) الوضع المرن: بنفتح وردية للكاشير. القفل الاستشاري بيمنع إن عمليتين
  --    متزامنتين (فاتورة وحركة كاش تانية) يفتحوا ورديتين لنفس الشخص؛
  --    والفهرس الفريد `uniq_shifts_open_per_user` هو الحاجز الأخير لو حصل
  --    سباق بره المسار ده.
  perform pg_advisory_xact_lock(
    hashtext('shift_auto_open:' || new.company_id::text || ':' || coalesce(v_actor::text, '?'))
  );

  select s.id
    into v_shift_id
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is not null then
    new.shift_id := v_shift_id;
    return new;
  end if;

  select cm.id into v_cashier_id
    from public.company_members cm
   where cm.company_id = new.company_id
     and cm.user_id = v_actor
     and cm.is_active
   order by (cm.role = 'owner') desc
   limit 1;

  if v_cashier_id is null then
    -- مستخدم مش عضو في الشركة: مينفعش نفتح وردية باسمه. نفس رسالة الأول.
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it is not an active member of this company.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  -- الوردية على مستوى الشركة (branch_id فاضي): نفس الخزنة الرئيسية اللي
  -- شاملة الفروع، ومفيش عمود فرع على cash_accounts أصلاً.
  insert into public.shifts (
    company_id, branch_id, cashier_id, user_id, opening_balance, opening_float,
    business_date, status, notes
  ) values (
    new.company_id, null, v_cashier_id, v_actor, 0, 0,
    v_today, 'open', 'وردية اتفتحت تلقائيًا مع أول حركة كاش'
  )
  returning id into v_shift_id;

  new.shift_id := v_shift_id;
  return new;
end;
$function$;

comment on function public.trg_cash_transactions_require_open_shift() is
  'وردية الكاش: لو company_settings.require_shift_close مقفول (الافتراضي) الحركة بتفتح وردية تلقائيًا أو بتتربط بالمفتوحة حتى لو من يوم سابق؛ لو مشغّل، الرفض زي قبل 19 ديسمبر.';
