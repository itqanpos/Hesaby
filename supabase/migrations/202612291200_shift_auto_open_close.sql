-- ============================================================================
-- 202612291200_shift_auto_open_close.sql
--
-- قرار محمد (29 ديسمبر، تليجرام 298928104 و 298979729):
--   * الفتح التلقائي: أول ما الكاشير يفتح التطبيق في يوم جديد — مش ميعاد ثابت.
--   * القفل الإجباري: قبل اليوم الجديد (12 بالليل)، يومي.
--   * اليوم الجديد يفتح «بالموجود»: الرصيد اللي في الدرج هو رصيد الفتح.
--   * الوردية اللي بتتقفل من غير جرد: المعدود بيفضل **فاضي** والفرق بيفضل
--     مفتوح في تقريرها لحد ما حد يسجّله — مفيش تصفير ولا مسح.
--
-- إعدادين جديدين على company_settings، الاتنين **مقفولين افتراضيًا**:
--   shift_auto_open   — التطبيق بيفتح وردية النهاردة لوحده بالرصيد الموجود.
--   shift_auto_close  — وردية اليوم اللي فات بتتقفل إجباريًا قبل اليوم الجديد.
--
-- و«بالموجود» محسوب من نفس مصدر الحقيقة اللي التقفيل بيقرا منه:
-- `shift_expected_cash` = الافتتاحي + حركات حسابات الكاش (من غير بطاقة/بنك)،
-- ولو الوردية ليها حركة `shift_opening` الافتتاحي داخل في الحركات خلاص.
--
-- مفيش أي تغيير على شركة موجودة: الإعدادين مقفولين، والسلوك القديم بالحرف.
-- الملف idempotent: كل حاجة `if not exists` / `create or replace`.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1) الأعمدة
-- ----------------------------------------------------------------------------

alter table public.company_settings
  add column if not exists shift_auto_open  boolean not null default false,
  add column if not exists shift_auto_close boolean not null default false;

comment on column public.company_settings.shift_auto_open is
  'لما يتشغّل: التطبيق بيفتح وردية لكل مستخدم أول ما يفتحه في يوم جديد، والرصيد الافتتاحي = المتوقع في آخر وردية مقفولة (الموجود في الدرج).';
comment on column public.company_settings.shift_auto_close is
  'لما يتشغّل: أي وردية من يوم سابق بتتقفل إجباريًا قبل اليوم الجديد. المعدود بيفضل فاضي (بدون جرد) والفرق بيفضل مفتوح لحد ما حد يسجّله.';

-- `close_reason`: 'manual' (قفل بإيد) أو 'auto' (قفل إجباري قبل اليوم الجديد).
alter table public.shifts
  add column if not exists close_reason text not null default 'manual';

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'shifts_close_reason_check'
       and conrelid = 'public.shifts'::regclass
  ) then
    alter table public.shifts
      add constraint shifts_close_reason_check
      check (close_reason in ('manual', 'auto'));
  end if;
end $$;

comment on column public.shifts.close_reason is
  'manual = اتقفلت بإيد صاحبها أو مدير. auto = اتقفلت إجباريًا قبل اليوم الجديد، والمعدود لسه ما اتسجلش.';

-- `counted_late`: المعدود ده اتسجل **بعد** القفل (تصحيح قفل إجباري بدون جرد).
alter table public.shifts
  add column if not exists counted_late boolean not null default false;

comment on column public.shifts.counted_late is
  'true = المعدود اتكتب بعد ما الوردية اتقفلت إجباريًا. الفرق محسوب على نفس الوردية، مش على وردية النهاردة.';

-- ----------------------------------------------------------------------------
-- 2) المتوقع في الدرج — مصدر واحد للحساب
-- ----------------------------------------------------------------------------

create or replace function public.shift_expected_cash(p_shift_id uuid)
returns numeric
language sql
stable
security definer
set search_path to 'public'
as $fn$
  select case
           when exists (
             select 1 from public.cash_transactions ct
              where ct.shift_id = p_shift_id
                and ct.source_type = 'shift_opening'
           )
           then coalesce(m.movement, 0)
           else coalesce(s.opening_float, s.opening_balance, 0) + coalesce(m.movement, 0)
         end
    from public.shifts s
    left join lateral (
      select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0) as movement
        from public.cash_transactions ct
        join public.cash_accounts ca on ca.id = ct.account_id
       where ct.shift_id = p_shift_id
         and ca.type = 'cash'
    ) m on true
   where s.id = p_shift_id;
$fn$;

comment on function public.shift_expected_cash(uuid) is
  'المتوقع في الدرج لوردية: الافتتاحي + حركات حسابات الكاش. نفس حساب close_shift_with_count بالحرف.';

revoke all on function public.shift_expected_cash(uuid) from public;

-- ----------------------------------------------------------------------------
-- 3) القفل الإجباري: المعدود بيفضل فاضي والفرق بيفضل مفتوح
-- ----------------------------------------------------------------------------

create or replace function public.close_shift_auto(p_shift_id uuid)
returns public.shifts
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_shift    public.shifts;
  v_expected numeric;
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  -- مقفولة خلاص: مفيش حاجة نعملها (نداء مكرر من مهمة مجدولة أو من التطبيق).
  if v_shift.status <> 'open' then
    return v_shift;
  end if;

  v_expected := public.shift_expected_cash(p_shift_id);

  -- **مفيش counted_cash هنا**: محدش عدّ الفلوس، فمفيش رقم بيتكتب بالنيابة عنه.
  -- الفرق بيفضل NULL = «لسه ما اتسجلش» في التقرير، ولحد ما حد يسجّل المعدود
  -- بـ record_late_shift_count.
  update public.shifts
     set status                   = 'closed',
         closed_at                = now(),
         opening_float            = coalesce(v_shift.opening_float, v_shift.opening_balance, 0),
         expected_closing_balance = v_expected,
         counted_cash             = null,
         actual_closing_balance   = null,
         variance                 = null,
         difference               = null,
         close_reason             = 'auto',
         counted_late             = false,
         notes                    = trim(both ' ·' from concat_ws(
                                      ' · ',
                                      nullif(btrim(coalesce(v_shift.notes, '')), ''),
                                      'اتقفلت إجباريًا قبل اليوم الجديد — من غير جرد'))
   where id = p_shift_id
  returning * into v_shift;

  return v_shift;
end;
$fn$;

comment on function public.close_shift_auto(uuid) is
  'قفل إجباري لوردية مفتوحة: بالمتوقع، من غير معدود، close_reason = auto. الفرق بيفضل NULL عشان يبان إنه لسه ما اتسجلش.';

revoke all on function public.close_shift_auto(uuid) from public;

-- ----------------------------------------------------------------------------
-- 4) قفل كل ورديات الأيام اللي فاتت في شركة
-- ----------------------------------------------------------------------------

create or replace function public.close_stale_shifts(p_company_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_actor uuid := auth.uid();
  v_tz    text;
  v_today date;
  v_count integer := 0;
  v_id    uuid;
begin
  if p_company_id is null then
    return 0;
  end if;

  -- من التطبيق: لازم عضو في الشركة. من مهمة مجدولة (مفيش مستخدم) بنكمّل.
  if v_actor is not null and not public.is_company_member(p_company_id) then
    raise exception using errcode = '42501', message = 'not_company_member';
  end if;

  if not coalesce(
       (select cs.shift_auto_close from public.company_settings cs
         where cs.company_id = p_company_id), false) then
    return 0;
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz    := coalesce(v_tz, 'Africa/Cairo');
  v_today := (now() at time zone v_tz)::date;

  for v_id in
    select s.id
      from public.shifts s
     where s.company_id = p_company_id
       and s.status = 'open'
       and coalesce(s.business_date, (s.opened_at at time zone v_tz)::date) < v_today
     order by s.opened_at
  loop
    perform public.close_shift_auto(v_id);
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$fn$;

comment on function public.close_stale_shifts(uuid) is
  'بيقفل كل وردية مفتوحة من يوم سابق في الشركة (لو shift_auto_close شغال). بيرجع عدد الورديات اللي اتقفلت.';

grant execute on function public.close_stale_shifts(uuid) to authenticated;

create or replace function public.close_stale_shifts_all()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_company uuid;
  v_total   integer := 0;
begin
  for v_company in
    select cs.company_id from public.company_settings cs where cs.shift_auto_close
  loop
    v_total := v_total + public.close_stale_shifts(v_company);
  end loop;
  return v_total;
end;
$fn$;

revoke all on function public.close_stale_shifts_all() from public;

-- ----------------------------------------------------------------------------
-- 5) الفتح التلقائي «بالموجود»
-- ----------------------------------------------------------------------------

create or replace function public.open_shift_auto(p_company_id uuid, p_branch_id uuid default null)
returns public.shifts
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_actor  uuid := auth.uid();
  v_member uuid;
  v_shift  public.shifts;
  v_tz     text;
  v_today  date;
  v_float  numeric := 0;
begin
  if v_actor is null then
    raise exception using errcode = '42501', message = 'not_authenticated';
  end if;

  if not public.is_company_member(p_company_id) then
    raise exception using errcode = '42501', message = 'not_company_member';
  end if;

  -- وردية مفتوحة خلاص: بنرجعها زي ما هي (النداء بيحصل مع كل فتح للتطبيق).
  select * into v_shift
    from public.shifts
   where company_id = p_company_id
     and user_id = v_actor
     and status = 'open'
   order by opened_at desc
   limit 1;
  if v_shift.id is not null then
    return v_shift;
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz    := coalesce(v_tz, 'Africa/Cairo');
  v_today := (now() at time zone v_tz)::date;

  -- «بالموجود»: المعدود في آخر وردية مقفولة، وإلا المتوقع بتاعها.
  select coalesce(s.counted_cash, s.expected_closing_balance, 0)
    into v_float
    from public.shifts s
   where s.company_id = p_company_id
     and s.user_id = v_actor
     and s.status = 'closed'
   order by coalesce(s.closed_at, s.opened_at) desc
   limit 1;
  v_float := coalesce(v_float, 0);

  select cm.id into v_member
    from public.company_members cm
   where cm.company_id = p_company_id
     and cm.user_id = v_actor
     and cm.is_active
   order by (cm.role = 'owner') desc
   limit 1;

  if v_member is null then
    raise exception using errcode = '42501', message = 'not_company_member';
  end if;

  perform pg_advisory_xact_lock(
    hashtext('shift_auto_open:' || p_company_id::text || ':' || v_actor::text)
  );

  insert into public.shifts (
    company_id, branch_id, cashier_id, user_id, opening_balance, opening_float,
    business_date, status, notes
  ) values (
    p_company_id, p_branch_id, v_member, v_actor, v_float, v_float,
    v_today, 'open', 'وردية النهاردة مفتوحة بالرصيد الموجود (فتح تلقائي)'
  )
  returning * into v_shift;

  return v_shift;
end;
$fn$;

comment on function public.open_shift_auto(uuid, uuid) is
  'بتفتح وردية النهاردة للمستخدم الحالي بالرصيد الموجود في الدرج، أو بترجع المفتوحة لو موجودة.';

grant execute on function public.open_shift_auto(uuid, uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 6) تسجيل المعدود بعد قفل إجباري
-- ----------------------------------------------------------------------------

create or replace function public.record_late_shift_count(p_shift_id uuid, p_counted_cash numeric)
returns public.shifts
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_shift    public.shifts;
  v_expected numeric;
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  if not public.has_company_role(v_shift.company_id, array['owner', 'admin', 'manager']) then
    raise exception using errcode = '42501', message = 'not_allowed';
  end if;

  if v_shift.status <> 'closed' then
    raise exception using errcode = 'P0001', message = 'shift_still_open';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception using errcode = 'P0001', message = 'counted_cash_required';
  end if;

  v_expected := coalesce(v_shift.expected_closing_balance, public.shift_expected_cash(p_shift_id));

  -- الفرق بيتحسب على **نفس** الوردية المقفولة، مش على وردية النهاردة.
  update public.shifts
     set counted_cash             = p_counted_cash,
         actual_closing_balance   = p_counted_cash,
         expected_closing_balance = v_expected,
         variance                 = p_counted_cash - v_expected,
         difference               = p_counted_cash - v_expected,
         counted_late             = true
   where id = p_shift_id
  returning * into v_shift;

  return v_shift;
end;
$fn$;

comment on function public.record_late_shift_count(uuid, numeric) is
  'المدير/المالك بيسجّل المعدود بعد قفل إجباري من غير جرد. الفرق بيتحسب على نفس الوردية.';

grant execute on function public.record_late_shift_count(uuid, numeric) to authenticated;

-- ----------------------------------------------------------------------------
-- 7) الحارس: القفل والفتح التلقائي من جوه حركة الكاش نفسها
-- ----------------------------------------------------------------------------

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
  v_auto_close     boolean := false;
  v_auto_open      boolean := false;
  v_stale_id       uuid;
  v_float          numeric := 0;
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
  select coalesce(cs.require_shift_close, false),
         coalesce(cs.shift_auto_close, false),
         coalesce(cs.shift_auto_open, false)
    into v_require_close, v_auto_close, v_auto_open
    from public.company_settings cs
   where cs.company_id = new.company_id;
  v_require_close := coalesce(v_require_close, false);
  v_auto_close    := coalesce(v_auto_close, false);
  v_auto_open     := coalesce(v_auto_open, false);

  -- 3.5) «القفل الإجباري»: وردية من يوم سابق بتتقفل قبل أي حركة النهاردة.
  --      بتتقفل بالمتوقع، والمعدود بيفضل فاضي، ومعلّمة close_reason = 'auto'
  --      عشان التقرير يقول «اتقفلت إجباريًا من غير جرد» والفرق ما يتصفّرش.
  if v_auto_close and v_actor is not null then
    for v_stale_id in
      select s.id
        from public.shifts s
       where s.company_id = new.company_id
         and s.user_id = v_actor
         and s.status = 'open'
         and coalesce(s.business_date, (s.opened_at at time zone v_tz)::date) < v_today
       order by s.opened_at
    loop
      perform public.close_shift_auto(v_stale_id);
    end loop;
  end if;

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
  -- «الفتح التلقائي» بيفتح بالرصيد الموجود في الدرج (المتوقع في آخر وردية
  -- مقفولة)، مش بصفر. لو الإعداد مقفول، السلوك القديم بالحرف: صفر وتنبيه.
  if v_auto_open then
    select coalesce(s.counted_cash, s.expected_closing_balance, 0)
      into v_float
      from public.shifts s
     where s.company_id = new.company_id
       and s.user_id = v_actor
       and s.status = 'closed'
     order by coalesce(s.closed_at, s.opened_at) desc
     limit 1;
    v_float := coalesce(v_float, 0);
  end if;

  insert into public.shifts (
    company_id, branch_id, cashier_id, user_id, opening_balance, opening_float,
    business_date, status, notes
  ) values (
    new.company_id, null, v_cashier_id, v_actor, v_float, v_float,
    v_today, 'open',
    case when v_auto_open
      then 'وردية النهاردة مفتوحة بالرصيد الموجود (فتح تلقائي)'
      else 'وردية اتفتحت تلقائيًا مع أول حركة كاش'
    end
  )
  returning id into v_shift_id;

  new.shift_id := v_shift_id;
  return new;
end;
$function$;

comment on function public.trg_cash_transactions_require_open_shift() is
  'وردية الكاش: قفل إجباري لوردية اليوم اللي فات لو shift_auto_close شغال، وفتح تلقائي بالرصيد الموجود لو shift_auto_open شغال، وإلا السلوك القديم (require_shift_close).';

-- ----------------------------------------------------------------------------
-- 8) مهمة مجدولة (اختياري): القفل بيحصل حتى لو مفيش جهاز مفتوح
-- ----------------------------------------------------------------------------

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    begin
      perform cron.unschedule('hesaby_shift_auto_close');
    exception when others then
      null;
    end;
    perform cron.schedule(
      'hesaby_shift_auto_close',
      '*/10 * * * *',
      $job$select public.close_stale_shifts_all();$job$
    );
  else
    raise notice 'pg_cron مش مفعّل — القفل الإجباري شغال من التطبيق ومن حارس حركة الكاش.';
  end if;
exception when others then
  raise notice 'تعذّر جدولة القفل التلقائي (%): القفل شغال من التطبيق ومن الحارس.', sqlerrm;
end $cron$;

commit;
