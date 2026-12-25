-- ============================================================================
-- Test      : cash_guard_account_scope_test.sql
-- Purpose   : ميجريشن 202612253900 — الحارس يقيس نفس اللي الشاشة بتعرضه.
--
-- الحالة (أ) — خزنة الفرع (ليها حساب):
--   1) شركة جديدة + وردية مفتوحة. الحساب النقدي والخزنة الرئيسية بقوا
--      بيتعملوا أوتوماتيك مع الشركة (`trg_companies_seed_cash`)، فالتست
--      **بيقراهم** ويكمّل عليهم، وبيعملهم بإيده بس لو مش موجودين.
--   2) حركة قديمة داخلة 1,000 **بدون `treasury_id`** (زي 206 صف على الحي).
--   3) حركة جديدة داخلة 1,000 **بخزنة** على نفس الحساب.
--   4) صادر 1,800 → لازم **يعدّي** (المتاح 2,000). قبل الإصلاح كان بيترفض
--      لأن الحارس كان شايف 1,000 بس.
--   5) صادر 300 → **يترفض** (المتاح 200)، والرسالة بتسمّي الخزنة.
--
-- الحالة (ب) — عهد مندوبين حقيقيين، كل واحد بحسابه:
--   6) مندوبين كاملين: مستخدم + عضوية شركة + صف `sales_reps`، وكل واحد ليه
--      خزنة عهدة وحساب نقدي خاص بيه.
--   7) مندوب أ عنده 500، مندوب ب عنده صفر.
--   8) صادر 300 من عهدة مندوب ب → **يترفض** والرسالة بتسمّي خزنته.
--   9) صادر 300 من عهدة مندوب أ → يعدّي وبيفضل 200، وخزنة ب تفضل صفر.
--
-- ملاحظة من الحي (٢٥ ديسمبر): `treasuries.cash_account_id` عمود **NOT NULL**
-- وعليه `treasuries_cash_account_unique`، فكل خزنة — بما فيها العهد — ليها
-- حسابها الخاص ومفيش خزنتين على حساب واحد. يعني فرع «الخزنة اللي مالهاش
-- حساب» في الحارس دفاعي بس، والنتيجة واحدة بالحساب أو بالخزنة.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f cash_guard_account_scope_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * تريجرات ملء الخزنة وتريجرات القيود معطّلة **جوه الـtransaction بس**
--     (وبترجع مع الـrollback)، عشان التست يقيس الحارس مش التريجرات التانية،
--     وكل حركة بتتكتب بخزنتها وحسابها صريح.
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
  v_tre_name text;
  v_shift   uuid;
  -- الحالة (ب)
  v_u_a     uuid := gen_random_uuid();
  v_u_b     uuid := gen_random_uuid();
  v_rep_a   uuid := gen_random_uuid();
  v_rep_b   uuid := gen_random_uuid();
  v_acc_a   uuid;
  v_acc_b   uuid;
  v_tre_a   uuid;
  v_tre_b   uuid;
  v_tre_a_name text := 'عهدة مندوب أ';
  v_tre_b_name text := 'عهدة مندوب ب';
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

  perform set_config('request.jwt.claim.sub', u1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', u1)::text, true);

  -- التريجرات اللي بتملّي الخزنة وبتعمل قيود: مش موضوع التست.
  alter table public.cash_transactions disable trigger aa_cash_transactions_fill_treasury;
  alter table public.cash_transactions disable trigger trg_cash_transactions_default_treasury;
  alter table public.cash_transactions disable trigger trg_gl_cash_other;
  alter table public.cash_transactions disable trigger trg_gl_cash_advance;

  -- فرع: نقرا الموجود أو نعمل واحد.
  select b.id into v_br
    from public.branches b
   where b.company_id = c1
   order by b.created_at
   limit 1;
  if v_br is null then
    insert into public.branches (company_id, name) values (c1, 'b1') returning id into v_br;
  end if;

  -- الحساب النقدي والخزنة الرئيسية: التريجر بيعملهم مع الشركة، فبنقراهم.
  select t.id, t.cash_account_id, t.name into v_tre, v_acc, v_tre_name
    from public.treasuries t
   where t.company_id = c1
     and t.kind = 'main'
   order by t.created_at
   limit 1;

  if v_acc is null then
    select a.id into v_acc
      from public.cash_accounts a
     where a.company_id = c1
       and a.type = 'cash'
     order by a.created_at
     limit 1;
  end if;
  if v_acc is null then
    insert into public.cash_accounts (company_id, name, type, is_active)
      values (c1, 'خزنة الاختبار', 'cash', true)
      returning id into v_acc;
  end if;
  if v_tre is null then
    insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, is_active)
      values (c1, v_br, 'خزنة الاختبار', 'main', v_acc, true)
      returning id into v_tre;
    v_tre_name := 'خزنة الاختبار';
  end if;

  insert into public.shifts (company_id, branch_id, cashier_id, user_id, status, opening_float)
    values (c1, v_br, u1, u1, 'open', 0) returning id into v_shift;

  -- ===================== الحالة (أ): خزنة الفرع =====================

  -- صف قديم بدون خزنة (نفس شكل الـ206 صف على QA Load Test).
  insert into public.cash_transactions
    (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
  values (c1, v_br, v_acc, null, 'in', 1000, 'manual', v_shift, u1);

  -- حركة جديدة بخزنة على نفس الحساب.
  insert into public.cash_transactions
    (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
  values (c1, v_br, v_acc, v_tre, 'in', 1000, 'manual', v_shift, u1);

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
      (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc, v_tre, 'out', 1800, 'manual', v_shift, u1);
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
      (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc, v_tre, 'out', 300, 'manual', v_shift, u1);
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
    if v_message is null or position(coalesce(v_tre_name, '') in v_message) = 0 then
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

  -- ================= الحالة (ب): عهد مندوبين، كل واحد بحسابه =================

  -- مندوب حقيقي = مستخدم + عضوية شركة + صف sales_reps (القيود بتطلبهم).
  insert into auth.users (id, email) values
    (v_u_a, 'cashguarda@test'),
    (v_u_b, 'cashguardb@test');
  insert into public.company_members (company_id, user_id, role, is_active) values
    (c1, v_u_a, 'cashier', true),
    (c1, v_u_b, 'cashier', true);

  insert into public.sales_reps (id, company_id, user_id, branch_id, rep_type, is_active)
    values (v_rep_a, c1, v_u_a, v_br, 'custody', true);
  insert into public.sales_reps (id, company_id, user_id, branch_id, rep_type, is_active)
    values (v_rep_b, c1, v_u_b, v_br, 'custody', true);

  insert into public.cash_accounts (company_id, name, type, is_active)
    values (c1, 'عهد مندوب أ', 'cash', true) returning id into v_acc_a;
  insert into public.cash_accounts (company_id, name, type, is_active)
    values (c1, 'عهد مندوب ب', 'cash', true) returning id into v_acc_b;

  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, sales_rep_id, is_active)
    values (c1, v_br, v_tre_a_name, 'rep_custody', v_acc_a, v_rep_a, true) returning id into v_tre_a;
  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, sales_rep_id, is_active)
    values (c1, v_br, v_tre_b_name, 'rep_custody', v_acc_b, v_rep_b, true) returning id into v_tre_b;

  update public.sales_reps set treasury_id = v_tre_a where id = v_rep_a;
  update public.sales_reps set treasury_id = v_tre_b where id = v_rep_b;

  -- مندوب أ عنده 500 في عهدته، ومندوب ب ولا حاجة.
  insert into public.cash_transactions
    (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
  values (c1, v_br, v_acc_a, v_tre_a, 'in', 500, 'custody_transfer_in', v_shift, u1);

  -- صادر 300 من عهدة مندوب ب → لازم يترفض (عهدته صفر) رغم إن عهدة زميله فيها 500.
  v_refused := false;
  v_message := null;
  begin
    insert into public.cash_transactions
      (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc_b, v_tre_b, 'out', 300, 'custody_transfer_out', v_shift, u1);
  exception when others then
    v_refused := true;
    get stacked diagnostics v_message = message_text;
  end;

  if not v_refused then
    v_fail := v_fail || 'صرف 300 من عهدة مندوب رصيدها صفر عدّى';
  elsif v_message is null or position(v_tre_b_name in v_message) = 0 then
    v_fail := v_fail || format('رسالة رفض العهدة لازم تسمّي خزنة مندوب ب وطلعت: %s', coalesce(v_message, 'null'));
  end if;

  -- صادر 300 من عهدة مندوب أ → يعدّي (عنده 500).
  v_refused := false;
  begin
    insert into public.cash_transactions
      (company_id, branch_id, account_id, treasury_id, direction, amount, source_type, shift_id, recorded_by)
    values (c1, v_br, v_acc_a, v_tre_a, 'out', 300, 'custody_transfer_out', v_shift, u1);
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
