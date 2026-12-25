-- ============================================================================
-- Test      : shift_opening_cash_test.sql
-- Purpose   : ميجريشن 202612253500 — افتتاحي أول وردية كحركة نقدية + قيد.
--
--   1) أول وردية في الشركة برصيد 1,000 → حركة `shift_opening` على الخزنة
--      الرئيسية بتاعة الفرع، وحركة واحدة بس.
--   2) القيد اترحّل: Dr 1101 1,000 / Cr 3101 1,000، ومفيش gl_posting_errors.
--   3) وردية تانية بعد قفل الأولى برصيد 500 → **مفيش حركة جديدة**
--      (الفلوس بقت في الدفتر، والفرق عند القفل بيتسجل shifts.variance).
--   4) وردية برصيد صفر → مفيش حركة.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f shift_opening_cash_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * الشركة والمستخدم والحسابات بيتعملوا جوه التست.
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
  v_s1      uuid;
  v_s2      uuid;
  v_s3      uuid;
  v_cnt     int;
  v_amt     numeric;
  v_dir     text;
  v_accid   uuid;
  v_shiftid uuid;
  v_recby   uuid;
  v_dr      numeric;
  v_cr      numeric;
  v_errs    int;
  v_fail    text[] := array[]::text[];
begin
  -- ── تجهيز ──────────────────────────────────────────────────────────
  insert into public.companies (id, name) values (c1, 't-shift-opening');
  insert into auth.users (id, email) values (u1, 'shiftopening@test');
  insert into public.company_members (company_id, user_id, role, is_active)
    values (c1, u1, 'owner', true);

  insert into public.branches (company_id, name) values (c1, 'b1')
    returning id into v_br;

  insert into public.cash_accounts (company_id, name, type, is_active)
    values (c1, 'الخزنة الرئيسية', 'cash', true)
    returning id into v_acc;

  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, is_active)
    values (c1, v_br, 'الخزنة الرئيسية', 'main', v_acc, true)
    returning id into v_tre;

  -- دليل حسابات صغير: الخزنة ورأس المال بس (gl_ready بيبقى true).
  insert into public.gl_accounts (company_id, code, name, kind, normal_side)
    values (c1, '1101', 'النقدية بالخزنة', 'asset', 'debit'),
           (c1, '3101', 'رأس المال', 'equity', 'credit');

  -- ── 1) أول وردية برصيد 1,000 ──────────────────────────────────────
  insert into public.shifts (company_id, branch_id, cashier_id, user_id, status, opening_float)
    values (c1, v_br, u1, u1, 'open', 1000)
    returning id into v_s1;

  select count(*), coalesce(sum(amount), 0) into v_cnt, v_amt
    from public.cash_transactions
   where company_id = c1 and source_type = 'shift_opening';

  if v_cnt <> 1 then
    v_fail := v_fail || format('حركات shift_opening اتوقع 1 وطلع %s', v_cnt);
  end if;
  if v_amt <> 1000 then
    v_fail := v_fail || format('مبلغ الحركة اتوقع 1000 وطلع %s', v_amt);
  end if;

  select direction, account_id, shift_id, recorded_by
    into v_dir, v_accid, v_shiftid, v_recby
    from public.cash_transactions
   where company_id = c1 and source_type = 'shift_opening'
   limit 1;

  if v_dir is distinct from 'in' then
    v_fail := v_fail || format('الاتجاه اتوقع in وطلع %s', v_dir);
  end if;
  if v_accid is distinct from v_acc then
    v_fail := v_fail || format('الحساب اتوقع %s وطلع %s', v_acc, v_accid);
  end if;
  if v_shiftid is distinct from v_s1 then
    v_fail := v_fail || format('الوردية اتوقع %s وطلع %s', v_s1, v_shiftid);
  end if;
  if v_recby is distinct from u1 then
    v_fail := v_fail || format('recorded_by اتوقع %s وطلع %s', u1, v_recby);
  end if;

  -- ── 2) القيد ──────────────────────────────────────────────────────
  select count(*) into v_errs from public.gl_posting_errors where company_id = c1;
  if v_errs <> 0 then
    v_fail := v_fail || format('فيه %s خطأ ترحيل — القيد مارحّلش', v_errs);
  end if;

  select coalesce(sum(l.debit), 0) into v_dr
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where e.company_id = c1 and e.source_type = 'shift_opening'
     and a.code = '1101';

  select coalesce(sum(l.credit), 0) into v_cr
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where e.company_id = c1 and e.source_type = 'shift_opening'
     and a.code = '3101';

  if v_dr <> 1000 or v_cr <> 1000 then
    v_fail := v_fail || format('القيد اتوقع Dr 1101 1000 / Cr 3101 1000، وطلع Dr %s / Cr %s', v_dr, v_cr);
  end if;

  -- ── 3) قفل الأولى وفتح تانية برصيد 500 → مفيش حركة جديدة ─────────
  update public.shifts
     set status = 'closed', closed_at = now(),
         counted_cash = 600, variance = 600 - 1000
   where id = v_s1;

  insert into public.shifts (company_id, branch_id, cashier_id, user_id, status, opening_float)
    values (c1, v_br, u1, u1, 'open', 500)
    returning id into v_s2;

  select count(*) into v_cnt
    from public.cash_transactions
   where company_id = c1 and source_type = 'shift_opening';
  if v_cnt <> 1 then
    v_fail := v_fail || format('وردية تانية عملت حركة افتتاحي — العدد بقى %s', v_cnt);
  end if;

  -- ── 4) وردية برصيد صفر → مفيش حركة ───────────────────────────────
  update public.shifts set status = 'closed', closed_at = now() where id = v_s2;
  insert into public.shifts (company_id, branch_id, cashier_id, user_id, status, opening_float)
    values (c1, v_br, u1, u1, 'open', 0)
    returning id into v_s3;

  select count(*) into v_cnt
    from public.cash_transactions
   where company_id = c1;
  if v_cnt <> 1 then
    v_fail := v_fail || format('عدد الحركات النهائي اتوقع 1 وطلع %s', v_cnt);
  end if;

  if array_length(v_fail, 1) > 0 then
    raise exception E'فحوص افتتاحي الوردية فشلت:\n%', array_to_string(v_fail, E'\n')
      using errcode = 'P0001';
  end if;

  raise notice 'كل فحوص افتتاحي الوردية عدّت (حركة واحدة، قيد Dr 1101 / Cr 3101، مفيش تكرار)';
end;
$$;

rollback;
