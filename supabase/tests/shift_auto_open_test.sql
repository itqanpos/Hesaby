-- ============================================================================
-- Test      : shift_auto_open_test.sql
-- Purpose   : قرار محمد (19 ديسمبر) — الوردية مش شرط للبيع.
--
--   1) حركة كاش ومفيش وردية مفتوحة → الحارس بيفتح وردية للكاشير ويربطها
--      بالحركة. الكاش مش بيتوه، والحركة بتظهر في تقرير الوردية.
--   2) حركة تانية لنفس الشخص → نفس الوردية، ومفيش وردية تانية بتتفتح
--      (الفهرس الفريد uniq_shifts_open_per_user + القفل الاستشاري).
--   3) الشركة اللي بتشغّل «إلزام إغلاق الوردية» → الحركة بتترفض زي قبل
--      19 ديسمبر بالحرف.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f shift_auto_open_test.sql
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v company_id=<uuid> -f shift_auto_open_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * الحارس `hesaby.cash_shift_guard` سايبه شغال — إحنا بنختبر الحارس نفسه.
-- ============================================================================

\set ON_ERROR_STOP on

\if :{?company_id}
\else
  \set company_id c1e86976-6aa6-4878-bc82-5dbae0633848
\endif

begin;

select set_config('test.company_id', :'company_id', true);

-- ----------------------------------------------------------------------------
-- 0) الأعمدة المطلوبة
-- ----------------------------------------------------------------------------
do $$
declare
  v_missing text[] := array[]::text[];
  v_pair    record;
begin
  for v_pair in
    select * from (values
      ('cash_accounts', 'company_id'),
      ('cash_accounts', 'id'),
      ('cash_accounts', 'type'),
      ('cash_transactions', 'account_id'),
      ('cash_transactions', 'amount'),
      ('cash_transactions', 'company_id'),
      ('cash_transactions', 'direction'),
      ('cash_transactions', 'recorded_by'),
      ('cash_transactions', 'shift_id'),
      ('company_members', 'company_id'),
      ('company_members', 'id'),
      ('company_members', 'is_active'),
      ('company_members', 'user_id'),
      ('company_settings', 'company_id'),
      ('company_settings', 'require_shift_close'),
      ('shifts', 'business_date'),
      ('shifts', 'cashier_id'),
      ('shifts', 'company_id'),
      ('shifts', 'id'),
      ('shifts', 'status'),
      ('shifts', 'user_id')
    ) as t(tbl, col)
  loop
    if not exists (
      select 1 from information_schema.columns
       where table_schema = 'public'
         and table_name = v_pair.tbl
         and column_name = v_pair.col
    ) then
      v_missing := v_missing || (v_pair.tbl || '.' || v_pair.col);
    end if;
  end loop;

  if (select count(*) from unnest(v_missing) m) > 0 then
    raise exception 'سكربت الاختبار ده مبني على أعمدة مش موجودة: %',
      array_to_string(v_missing, ', ') using errcode = '42703';
  end if;
end;
$$;

do $$
declare
  v_company   uuid;
  v_user_a    uuid := gen_random_uuid();
  v_user_b    uuid := gen_random_uuid();
  v_member_a  uuid;
  v_member_b  uuid;
  v_account   uuid;
  v_ct1       uuid;
  v_ct2       uuid;
  v_shift1    uuid;
  v_shift2    uuid;
  v_open      int;
  v_in_shift  int;
  v_today     date;
  v_tz        text;
  v_refused   boolean := false;
  v_prev      boolean;
begin
  v_company := current_setting('test.company_id')::uuid;

  if not exists (select 1 from public.companies where id = v_company) then
    raise exception 'الشركة % مش موجودة', v_company;
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz from public.companies c where c.id = v_company;
  v_today := (now() at time zone coalesce(v_tz, 'Africa/Cairo'))::date;

  select id into v_account
    from public.cash_accounts
   where company_id = v_company and type = 'cash'
   order by created_at nulls last, id
   limit 1;

  if v_account is null then
    raise exception 'مفيش حساب نقدي للشركة %', v_company;
  end if;

  -- عضوين اختبار جُدد (بيترجعوا مع الـrollback) — عشان نبدأ من غير أي وردية
  -- مفتوحة، وما نلمسش ورديات حد حقيقي.
  insert into public.company_members (company_id, user_id, is_active, role)
  values (v_company, v_user_a, true, 'cashier')
  returning id into v_member_a;

  insert into public.company_members (company_id, user_id, is_active, role)
  values (v_company, v_user_b, true, 'cashier')
  returning id into v_member_b;

  select coalesce(require_shift_close, false) into v_prev
    from public.company_settings where company_id = v_company;
  update public.company_settings
     set require_shift_close = false
   where company_id = v_company;

  -- --------------------------------------------------------------------------
  -- 1) حركة كاش من غير وردية → وردية بتتفتح تلقائيًا والحركة بتتربط بيها
  -- --------------------------------------------------------------------------
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date
  ) values (
    v_company, v_account, 'in', 125.50, 'manual', 'TEST-SHIFT-AUTO-125.50',
    'اختبار فتح وردية تلقائي', v_user_a, now()
  ) returning id into v_ct1;

  select shift_id into v_shift1
    from public.cash_transactions where id = v_ct1;

  if v_shift1 is null then
    raise exception 'الحركة اتسجلت من غير وردية — الحارس ما فتحش وردية';
  end if;

  if not exists (
    select 1 from public.shifts s
     where s.id = v_shift1
       and s.company_id = v_company
       and s.user_id = v_user_a
       and s.status = 'open'
       and s.business_date = v_today
  ) then
    raise exception 'الوردية المفتوحة تلقائيًا مش للشخص الصح أو مش بتاريخ النهاردة (%)', v_shift1;
  end if;

  if not exists (
    select 1 from public.shifts s
     where s.id = v_shift1 and s.cashier_id = v_member_a
  ) then
    raise exception 'الوردية اتفتحت بـcashier_id غلط — المتوقع عضو الشركة %', v_member_a;
  end if;

  select count(*) into v_in_shift
    from public.cash_transactions
   where shift_id = v_shift1;
  if v_in_shift < 1 then
    raise exception 'الحركة مش ظاهرة في الوردية %', v_shift1;
  end if;

  -- --------------------------------------------------------------------------
  -- 2) حركة تانية لنفس الشخص → نفس الوردية، ومفيش وردية تانية مفتوحة
  -- --------------------------------------------------------------------------
  insert into public.cash_transactions (
    company_id, account_id, direction, amount, source_type, reference, notes,
    recorded_by, transaction_date
  ) values (
    v_company, v_account, 'in', 75.00, 'manual', 'TEST-SHIFT-AUTO-75',
    'اختبار منع فتح وردية تانية', v_user_a, now()
  ) returning id into v_ct2;

  select shift_id into v_shift2 from public.cash_transactions where id = v_ct2;

  if v_shift2 is distinct from v_shift1 then
    raise exception 'الحركة التانية اتفتحت لها وردية تانية (% بدل %)', v_shift2, v_shift1;
  end if;

  select count(*) into v_open
    from public.shifts
   where company_id = v_company and user_id = v_user_a and status = 'open';
  if v_open <> 1 then
    raise exception 'فيه % وردية مفتوحة لنفس الشخص — لازم واحدة', v_open;
  end if;

  -- --------------------------------------------------------------------------
  -- 3) الإعداد المشدّد: الحركة بتترفض زي قبل 19 ديسمبر (عضو تاني من غير وردية)
  -- --------------------------------------------------------------------------
  update public.company_settings
     set require_shift_close = true
   where company_id = v_company;

  begin
    insert into public.cash_transactions (
      company_id, account_id, direction, amount, source_type, reference, notes,
      recorded_by, transaction_date
    ) values (
      v_company, v_account, 'in', 50, 'manual', 'TEST-SHIFT-STRICT-50',
      'اختبار الإعداد المشدّد', v_user_b, now()
    );
  exception when others then
    v_refused := true;
    if position('shift_required' in sqlerrm) = 0 then
      raise exception 'الإعداد المشدّد رفض الحركة برسالة غير متوقعة: %', sqlerrm;
    end if;
  end;

  if not v_refused then
    raise exception 'الإعداد المشدّد ما رفضش حركة كاش من غير وردية';
  end if;

  update public.company_settings
     set require_shift_close = coalesce(v_prev, false)
   where company_id = v_company;

  raise notice 'OK: فتح وردية تلقائي (125.50 + 75.00 على وردية واحدة %) · والوضع المشدّد بيرفض', v_shift1;
end;
$$;

rollback;
