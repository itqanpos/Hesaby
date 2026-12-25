-- ============================================================================
-- Test      : cash_balance_not_negative_test.sql
-- Purpose   : ميجريشن 202612253700 — قرار محمد «١ عند صفر».
--
--   1) حركة داخلة 600 → الرصيد 600.
--   2) حركة خارجة 900 → **بترفض** برسالة فيها المتاح والمطلوب، ومفيش صف
--      بيتكتب.
--   3) حركة خارجة **بالظبط** 600 → بتعدّي، والرصيد يبقى صفر.
--   4) حركة خارجة 0.01 بعد كده → بترفض (الرصيد صفر).
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f cash_balance_not_negative_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  c1        uuid := gen_random_uuid();
  u1        uuid := gen_random_uuid();
  v_br      uuid;
  v_acc     uuid;
  v_tre     uuid;
  v_shift   uuid;
  v_fail    text[] := array[]::text[];
  v_balance numeric;
  v_detail  text;
  v_refused boolean;
  v_rows    int;
begin
  insert into public.companies (id, name) values (c1, 't-cash-floor');
  insert into auth.users (id, email) values (u1, 'cashfloor@test');
  insert into public.company_members (company_id, user_id, role, is_active)
    values (c1, u1, 'owner', true);

  insert into public.branches (company_id, name) values (c1, 'b1') returning id into v_br;
  insert into public.cash_accounts (company_id, name, type, is_active)
    values (c1, 'الخزنة الرئيسية', 'cash', true) returning id into v_acc;
  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, is_active)
    values (c1, v_br, 'الخزنة الرئيسية', 'main', v_acc, true) returning id into v_tre;

  perform set_config('request.jwt.claim.sub', u1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', u1)::text, true);

  insert into public.shifts (company_id, branch_id, cashier_id, user_id, status, opening_float)
    values (c1, v_br, u1, u1, 'open', 0) returning id into v_shift;

  -- ١) وارد 600
  insert into public.cash_transactions
    (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
  values (c1, v_br, v_acc, 'in', 600, 'manual', v_shift, u1);

  select coalesce(sum(case when direction = 'in' then amount else -amount end), 0)
    into v_balance
    from public.cash_transactions where company_id = c1;
  if v_balance <> 600 then
    v_fail := v_fail || format('بعد الوارد 600 الرصيد اتوقع 600 وطلع %s', v_balance);
  end if;

  -- ٢) صادر 900 → يترفض
  v_refused := false;
  begin
    insert into public.cash_transactions
      (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc, 'out', 900, 'manual', v_shift, u1);
  exception when others then
    v_refused := true;
    get stacked diagnostics v_detail = pg_exception_detail;
  end;

  if not v_refused then
    v_fail := v_fail || 'صادر 900 والرصيد 600 عدّى — المفروض يترفض';
  end if;
  if v_refused and coalesce(v_detail, '') not like '%insufficient_cash%' then
    v_fail := v_fail || format('سبب الرفض مش واضح: %s', coalesce(v_detail, '(فاضي)'));
  end if;

  select count(*) into v_rows from public.cash_transactions where company_id = c1;
  if v_rows <> 1 then
    v_fail := v_fail || format('الحركة المرفوضة اتكتبت — عدد الصفوف %s', v_rows);
  end if;

  -- ٣) صادر 600 بالظبط → يعدّي
  insert into public.cash_transactions
    (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
  values (c1, v_br, v_acc, 'out', 600, 'manual', v_shift, u1);

  select coalesce(sum(case when direction = 'in' then amount else -amount end), 0)
    into v_balance
    from public.cash_transactions where company_id = c1;
  if v_balance <> 0 then
    v_fail := v_fail || format('بعد صرف 600 الرصيد اتوقع 0 وطلع %s', v_balance);
  end if;

  -- ٤) صادر 0.01 والرصيد صفر → يترفض
  v_refused := false;
  begin
    insert into public.cash_transactions
      (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc, 'out', 0.01, 'manual', v_shift, u1);
  exception when others then
    v_refused := true;
  end;
  if not v_refused then
    v_fail := v_fail || 'صادر 0.01 على رصيد صفر عدّى — المفروض يترفض';
  end if;

  if array_length(v_fail, 1) > 0 then
    raise exception E'فحوص حارس الرصيد فشلت:\n%', array_to_string(v_fail, E'\n')
      using errcode = 'P0001';
  end if;

  raise notice 'كل فحوص حارس الرصيد عدّت (900 مرفوض · 600 بالظبط عدّى · 0.01 على صفر مرفوض)';
end;
$$;

rollback;
