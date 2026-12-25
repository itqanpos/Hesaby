-- ============================================================================
-- Test      : stock_count_gl_posting_test.sql
-- Purpose   : ميجريشن 202612253600 — ترحيل الجرد.
--
--   1) أول جرد مؤكد للشركة: Dr 1301 / Cr 3101 (رأس المال) بقيمة الفرق.
--   2) جرد تاني بعده: Dr/Cr 1302 (فروق الجرد)، مش 3101.
--   3) مفيش gl_posting_errors.
--   4) جرد مفيش فيه فرق مابيعملش قيد.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f stock_count_gl_posting_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  c1     uuid := gen_random_uuid();
  u1     uuid := gen_random_uuid();
  v_br   uuid;
  v_unit uuid;
  v_p1   uuid;
  v_s1   uuid;
  v_s2   uuid;
  v_s3   uuid;
  v_dr   numeric;
  v_cr   numeric;
  v_cnt  int;
  v_errs int;
  v_fail text[] := array[]::text[];
begin
  insert into public.companies (id, name) values (c1, 't-stock-gl');
  insert into auth.users (id, email) values (u1, 'stockgl@test');
  insert into public.company_members (company_id, user_id, role, is_active)
    values (c1, u1, 'owner', true);

  insert into public.branches (company_id, name) values (c1, 'b1') returning id into v_br;
  insert into public.units (company_id, name) values (c1, 'قطعة') returning id into v_unit;
  insert into public.products (company_id, default_unit_id, name, cost_price)
    values (c1, v_unit, 'p1', 100) returning id into v_p1;

  insert into public.gl_accounts (company_id, code, name, kind, normal_side)
    values (c1, '1301', 'المخزون', 'asset', 'debit'),
           (c1, '1302', 'فروق الجرد', 'asset', 'debit'),
           (c1, '3101', 'رأس المال', 'equity', 'credit');

  perform set_config('request.jwt.claim.sub', u1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', u1)::text, true);

  -- ── 1) الجرد الافتتاحي: 10 × 100 = 1,000 ───────────────────────────
  insert into public.stock_count_sessions (id, company_id, branch_id, status, created_by)
    values (gen_random_uuid(), c1, v_br, 'draft', u1) returning id into v_s1;
  insert into public.stock_count_items
    (company_id, session_id, product_id, unit_id, expected_quantity, actual_quantity)
    values (c1, v_s1, v_p1, v_unit, 0, 10);

  perform public.confirm_stock_count_session(v_s1);

  select coalesce(sum(l.debit), 0) into v_dr
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where e.company_id = c1 and e.source_type = 'stock_adjustment'
     and e.source_id = v_s1 and a.code = '1301';

  select coalesce(sum(l.credit), 0) into v_cr
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where e.company_id = c1 and e.source_type = 'stock_adjustment'
     and e.source_id = v_s1 and a.code = '3101';

  if v_dr <> 1000 or v_cr <> 1000 then
    v_fail := v_fail || format('الجرد الافتتاحي اتوقع Dr 1301 1000 / Cr 3101 1000، وطلع Dr %s / Cr %s', v_dr, v_cr);
  end if;

  -- ── 2) جرد تاني: عجز 2 × 100 = 200 مقابل 1302 ─────────────────────
  insert into public.stock_count_sessions (id, company_id, branch_id, status, created_by)
    values (gen_random_uuid(), c1, v_br, 'draft', u1) returning id into v_s2;
  insert into public.stock_count_items
    (company_id, session_id, product_id, unit_id, expected_quantity, actual_quantity)
    values (c1, v_s2, v_p1, v_unit, 10, 8);

  perform public.confirm_stock_count_session(v_s2);

  select coalesce(sum(l.debit), 0) into v_dr
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where e.company_id = c1 and e.source_type = 'stock_adjustment'
     and e.source_id = v_s2 and a.code = '1302';

  select coalesce(sum(l.credit), 0) into v_cr
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where e.company_id = c1 and e.source_type = 'stock_adjustment'
     and e.source_id = v_s2 and a.code = '1301';

  if v_dr <> 200 or v_cr <> 200 then
    v_fail := v_fail || format('جرد التسوية اتوقع Dr 1302 200 / Cr 1301 200، وطلع Dr %s / Cr %s', v_dr, v_cr);
  end if;

  -- ومفيش أي قيد على 3101 من الجرد التاني
  select count(*) into v_cnt
    from public.gl_journal_lines l
    join public.gl_accounts a on a.id = l.account_id
    join public.gl_journal_entries e on e.id = l.entry_id
   where e.company_id = c1 and e.source_id = v_s2 and a.code = '3101';
  if v_cnt <> 0 then
    v_fail := v_fail || format('الجرد التاني لمّس 3101 في %s سطر', v_cnt);
  end if;

  -- ── 3) جرد مفيش فيه فرق: مفيش قيد ─────────────────────────────────
  insert into public.stock_count_sessions (id, company_id, branch_id, status, created_by)
    values (gen_random_uuid(), c1, v_br, 'draft', u1) returning id into v_s3;
  insert into public.stock_count_items
    (company_id, session_id, product_id, unit_id, expected_quantity, actual_quantity)
    values (c1, v_s3, v_p1, v_unit, 8, 8);

  perform public.confirm_stock_count_session(v_s3);

  select count(*) into v_cnt
    from public.gl_journal_entries
   where company_id = c1 and source_id = v_s3;
  if v_cnt <> 0 then
    v_fail := v_fail || format('جرد مفيش فيه فرق عمل %s قيد', v_cnt);
  end if;

  -- ── 4) مفيش أخطاء ترحيل ───────────────────────────────────────────
  select count(*) into v_errs from public.gl_posting_errors where company_id = c1;
  if v_errs <> 0 then
    v_fail := v_fail || format('فيه %s خطأ ترحيل', v_errs);
  end if;

  if array_length(v_fail, 1) > 0 then
    raise exception E'فحوص ترحيل الجرد فشلت:\n%', array_to_string(v_fail, E'\n')
      using errcode = 'P0001';
  end if;

  raise notice 'كل فحوص ترحيل الجرد عدّت (افتتاحي → 3101، تسوية → 1302، صفر فرق → مفيش قيد)';
end;
$$;

rollback;
