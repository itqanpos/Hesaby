-- ============================================================================
-- Test      : cash_guard_account_scope_test.sql
-- Purpose   : ميجريشن 202612253900 — الحارس يقيس نفس اللي الشاشة بتعرضه.
--
-- الحالة (أ) — خزنة الفرع (ليها حساب):
--   1) شركة بخزنة رئيسية على حساب نقدي + وردية مفتوحة.
--   2) حركة قديمة داخلة 1,000 **بدون `treasury_id`** (زي 206 صف على الحي).
--   3) حركة جديدة داخلة 1,000 **بخزنة** على نفس الحساب.
--   4) صادر 1,800 → لازم **يعدّي** (المتاح 2,000). قبل الإصلاح كان بيترفض
--      لأن الحارس كان شايف 1,000 بس.
--   5) صادر 300 → **يترفض** (المتاح 200)، والرسالة بتسمّي الخزنة.
--
-- الحالة (ب) — عهد مندوبين على نفس حساب العهدة:
--   6) مندوب أ عنده 500، مندوب ب عنده صفر، والاتنين على نفس الحساب.
--   7) صادر 300 من خزنة مندوب ب → **يترفض** (خزنته صفر)، حتى لو الحساب المشترك
--      فيه 500. ده فلوس زميله.
--   8) صادر 300 من خزنة مندوب أ → يعدّي.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f cash_guard_account_scope_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * الصف القديم بيتكتب بتعطيل تريجرات ملء الخزنة لحظيًا، وبعدها تترجع.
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
  -- الحالة (ب)
  v_rep_a   uuid := gen_random_uuid();
  v_rep_b   uuid := gen_random_uuid();
  v_acc_c   uuid;
  v_tre_a   uuid;
  v_tre_b   uuid;
  v_balance numeric;
  v_detail  text;
  v_message text;
  v_fail    text[] := array[]::text[];
  v_refused boolean;
begin
  insert into public.companies (id, name) values (c1, 't-cash-guard-account');
  insert into auth.users (id, email) values (u1, 'cashguardacc@test');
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

  -- ===================== الحالة (أ): خزنة الفرع =====================

  -- صف قديم بدون خزنة: بنعطّل التريجرات اللي بتملّي `treasury_id`.
  alter table public.cash_transactions disable trigger aa_cash_transactions_fill_treasury;
  alter table public.cash_transactions disable trigger trg_cash_transactions_default_treasury;

  insert into public.cash_transactions
    (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
  values (c1, v_br, v_acc, null, 'in', 1000, 'manual', v_shift, u1);

  alter table public.cash_transactions enable trigger aa_cash_transactions_fill_treasury;
  alter table public.cash_transactions enable trigger trg_cash_transactions_default_treasury;

  -- حركة جديدة بخزنة على نفس الحساب.
  insert into public.cash_transactions
    (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
  values (c1, v_br, v_acc, 'in', 1000, 'manual', v_shift, u1);

  select count(*) filter (where treasury_id is null)
    into v_balance
    from public.cash_transactions where company_id = c1;
  if v_balance <> 1 then
    v_fail := v_fail || format('متوقع صف واحد بدون treasury_id وطلع %s', v_balance);
  end if;

  -- صادر 1,800 → لازم يعدّي.
  v_refused := false;
  begin
    insert into public.cash_transactions
      (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc, 'out', 1800, 'manual', v_shift, u1);
  exception when others then
    v_refused := true;
    get stacked diagnostics v_message = message_text;
    v_fail := v_fail || format(
      'صادر 1,800 اتوقع يعدّي (المتاح 2,000 = 1,000 قديم + 1,000 جديد) واترفض: %s', v_message);
  end;

  select coalesce(sum(case when direction = 'in' then amount else -amount end), 0)
    into v_balance
    from public.cash_transactions where company_id = c1;
  if v_balance <> 200 then
    v_fail := v_fail || format('بعد الصادر 1,800 المتوقع 200 وطلع %s', v_balance);
  end if;

  -- صادر 300 → يترفض، والرسالة بتسمّي الخزنة.
  v_refused := false;
  v_message := null;
  v_detail := null;
  begin
    insert into public.cash_transactions
      (company_id, branch_id, account_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc, 'out', 300, 'manual', v_shift, u1);
  exception when others then
    v_refused := true;
    get stacked diagnostics v_message = message_text, v_detail = pg_exception_detail;
  end;

  if not v_refused then
    v_fail := v_fail || 'صادر 300 كان لازم يترفض (المتاح 200)';
  else
    if coalesce(v_detail, '') <> 'insufficient_cash' then
      v_fail := v_fail || format('detail المتوقع insufficient_cash وطلع %s', coalesce(v_detail, 'null'));
    end if;
    if v_message is null or position('الخزنة الرئيسية' in v_message) = 0 then
      v_fail := v_fail || format('الرسالة لازم تسمّي الخزنة وطلعت: %s', coalesce(v_message, 'null'));
    end if;
    if v_message is null or position('200.00' in v_message) = 0 then
      v_fail := v_fail || format('الرسالة لازم تقول المتاح 200.00 وطلعت: %s', coalesce(v_message, 'null'));
    end if;
  end if;

  select count(*)
    into v_balance
    from public.cash_transactions
   where company_id = c1 and direction = 'out' and amount = 300;
  if v_balance <> 0 then
    v_fail := v_fail || 'الصادر المرفوض 300 اتكتب في الجدول';
  end if;

  -- ================= الحالة (ب): عهد مندوبين على حساب واحد =================

  insert into public.cash_accounts (company_id, name, type, is_active)
    values (c1, 'حساب العهد', 'cash', true) returning id into v_acc_c;

  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, sales_rep_id, is_active)
    values (c1, v_br, 'عهدة مندوب أ', 'rep_custody', null, v_rep_a, true) returning id into v_tre_a;
  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, sales_rep_id, is_active)
    values (c1, v_br, 'عهدة مندوب ب', 'rep_custody', null, v_rep_b, true) returning id into v_tre_b;

  -- مندوب أ عنده 500 على الحساب المشترك، ومندوب ب ولا حاجة.
  -- النوع `manual` مش `custody_transfer_in`: تريجر تحويل العهدة بيرفض أي خزنة
  -- مالهاش حساب نقدي، فالصفوف دي بتمثل داتا قائمة على حساب مشترك.
  insert into public.cash_transactions
    (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
  values (c1, v_br, v_acc_c, v_tre_a, 'in', 500, 'manual', v_shift, u1);

  -- صادر 300 من خزنة مندوب ب → لازم يترفض (خزنته صفر) رغم إن الحساب فيه 500.
  v_refused := false;
  v_message := null;
  begin
    insert into public.cash_transactions
      (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc_c, v_tre_b, 'out', 300, 'manual', v_shift, u1);
  exception when others then
    v_refused := true;
    get stacked diagnostics v_message = message_text;
  end;

  if not v_refused then
    v_fail := v_fail || 'صرف 300 من عهدة مندوب رصيدها صفر عدّى — الحارس بيقيس الحساب المشترك';
  elsif v_message is null or position('عهدة مندوب ب' in v_message) = 0 then
    v_fail := v_fail || format('رسالة رفض العهدة لازم تسمّي خزنة مندوب ب وطلعت: %s', coalesce(v_message, 'null'));
  end if;

  -- صادر 300 من خزنة مندوب أ → يعدّي (عنده 500).
  v_refused := false;
  begin
    insert into public.cash_transactions
      (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc_c, v_tre_a, 'out', 300, 'manual', v_shift, u1);
  exception when others then
    v_refused := true;
    get stacked diagnostics v_message = message_text;
    v_fail := v_fail || format('صرف 300 من عهدة مندوب أ (عنده 500) اتوقع يعدّي واترفض: %s', v_message);
  end;

  select coalesce(sum(case when direction = 'in' then amount else -amount end), 0)
    into v_balance
    from public.cash_transactions
   where company_id = c1 and treasury_id = v_tre_a;
  if v_balance <> 200 then
    v_fail := v_fail || format('بعد صرف 300 من عهدة مندوب أ المتوقع 200 وطلع %s', v_balance);
  end if;

  select coalesce(sum(case when direction = 'in' then amount else -amount end), 0)
    into v_balance
    from public.cash_transactions
   where company_id = c1 and treasury_id = v_tre_b;
  if v_balance <> 0 then
    v_fail := v_fail || format('عهدة مندوب ب لازم تفضل صفر وطلعت %s', v_balance);
  end if;

  if array_length(v_fail, 1) is not null then
    raise exception 'فشل اختبار حارس الرصيد (نطاق الحساب/العهدة): %', array_to_string(v_fail, ' | ');
  end if;

  raise notice 'كل فحوصات cash_guard_account_scope_test عدّت';
end $$;

rollback;
