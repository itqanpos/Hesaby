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
  -- الحالة التانية: شركة بخزنتين
  v_tre2    uuid;
  v_shift2  uuid;
  v_acc2    uuid;
  v_msg     text;
  -- الحالة التالتة: شركة بلا خزنة
  v_acc3    uuid;
  v_shift3  uuid;
  v_msg3    text;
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

  -- ── ٥) شركة بخزنتين: الحركة بتتوزن على خزنتها هي ────────────────────
  declare
    c2 uuid := gen_random_uuid();
    u2 uuid := gen_random_uuid();
    b2 uuid;
  begin
    insert into public.companies (id, name) values (c2, 't-cash-two-boxes');
    insert into auth.users (id, email) values (u2, 'twoboxes@test');
    insert into public.company_members (company_id, user_id, role, is_active)
      values (c2, u2, 'owner', true);
    insert into public.branches (company_id, name) values (c2, 'b2') returning id into b2;

    insert into public.cash_accounts (company_id, name, type, is_active)
      values (c2, 'خزنة مليانة', 'cash', true) returning id into v_acc;
    insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, is_active)
      values (c2, b2, 'خزنة مليانة', 'main', v_acc, true) returning id into v_tre;

    insert into public.cash_accounts (company_id, name, type, is_active)
      values (c2, 'خزنة فاضية', 'cash', true) returning id into v_acc2;
    insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, is_active)
      values (c2, b2, 'خزنة فاضية', 'main', v_acc2, true) returning id into v_tre2;

    perform set_config('request.jwt.claim.sub', u2::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', u2)::text, true);
    insert into public.shifts (company_id, branch_id, cashier_id, user_id, status, opening_float)
      values (c2, b2, u2, u2, 'open', 0) returning id into v_shift2;

    -- فلوس في الخزنة الأولى
    insert into public.cash_transactions
      (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
    values (c2, b2, v_acc, v_tre, 'in', 600, 'manual', v_shift2, u2);

    -- حركة على الخزنة اللي فيها فلوس → بتعدّي
    insert into public.cash_transactions
      (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
    values (c2, b2, v_acc, v_tre, 'out', 100, 'manual', v_shift2, u2);

    -- حركة على الخزنة الفاضية → بتترفض، والرسالة بتسمّي الخزنة الصح
    v_refused := false;
    v_msg := '';
    begin
      insert into public.cash_transactions
        (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
      values (c2, b2, v_acc2, v_tre2, 'out', 100, 'manual', v_shift2, u2);
    exception when others then
      v_refused := true;
      get stacked diagnostics v_msg = pg_exception_message;
    end;

    if not v_refused then
      v_fail := v_fail || 'حركة على خزنة فاضية عدّت — المفروض تترفض';
    elsif v_msg not like '%خزنة فاضية%' then
      v_fail := v_fail || format('الرسالة مش بتسمّي الخزنة الصح: %s', v_msg);
    end if;
  end;

  -- ── ٦) شركة بلا خزنة: الحارس بيشتغل على الحساب ─────────────────────
  declare
    c3 uuid := gen_random_uuid();
    u3 uuid := gen_random_uuid();
    b3 uuid;
  begin
    insert into public.companies (id, name) values (c3, 't-cash-no-box');
    insert into auth.users (id, email) values (u3, 'nobox@test');
    insert into public.company_members (company_id, user_id, role, is_active)
      values (c3, u3, 'owner', true);
    insert into public.branches (company_id, name) values (c3, 'b3') returning id into b3;

    insert into public.cash_accounts (company_id, name, type, is_active)
      values (c3, 'حساب بدون خزنة', 'cash', true) returning id into v_acc3;

    perform set_config('request.jwt.claim.sub', u3::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', u3)::text, true);
    insert into public.shifts (company_id, branch_id, cashier_id, user_id, status, opening_float)
      values (c3, b3, u3, u3, 'open', 0) returning id into v_shift3;

    insert into public.cash_transactions
      (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
    values (c3, b3, v_acc3, 'in', 500, 'manual', v_shift3, u3);

    v_refused := false;
    v_msg3 := '';
    begin
      insert into public.cash_transactions
        (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
      values (c3, b3, v_acc3, 'out', 600, 'manual', v_shift3, u3);
    exception when others then
      v_refused := true;
      get stacked diagnostics v_msg3 = pg_exception_message;
    end;

    if not v_refused then
      v_fail := v_fail || 'حركة 600 على حساب فيه 500 عدّت — المفروض تترفض';
    elsif v_msg3 not like '%حساب بدون خزنة%' then
      v_fail := v_fail || format('رسالة الحساب مش بتسمّي الحساب: %s', v_msg3);
    end if;

    -- وحركة بالظبط 500 بتعدّي
    insert into public.cash_transactions
      (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
    values (c3, b3, v_acc3, 'out', 500, 'manual', v_shift3, u3);
  end;

  if array_length(v_fail, 1) > 0 then
    raise exception E'فحوص حارس الرصيد فشلت:\n%', array_to_string(v_fail, E'\n')
      using errcode = 'P0001';
  end if;

  raise notice 'كل فحوص حارس الرصيد عدّت (خزنة واحدة · خزنتين · حساب بلا خزنة)';
end;
$$;

rollback;
