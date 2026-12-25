-- ============================================================================
-- Test      : stock_count_item_cost_test.sql
-- Purpose   : ميجريشن 202612253400 — تكلفة بنود الجرد.
--
--   1) صنف عنده رصيد بمتوسط تكلفة 55 وسعر تكلفة 40 → التكلفة 55 (المتوسط).
--   2) صنف من غير رصيد خالص، سعر تكلفته 40 → التكلفة 40 (سعر الصنف).
--   3) صنف عنده رصيد بمتوسط 0 (الافتراضي في القاعدة) وسعر تكلفة 40 → 40.
--      ده اللي `coalesce` لوحده بيغلط فيه، لأن average_cost مش NULL.
--   4) بند مفيش فرق فيه (متوقع = فعلي) → التكلفة بتتسجل على البند،
--      ومفيش حركة مخزون بتتعمل.
--   5) حركة التسوية نفسها بتحمل نفس التكلفة.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f stock_count_item_cost_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * الشركة والمستخدم بيتعملوا جوه التست (مش بيانات حقيقية).
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  c1        uuid := gen_random_uuid();
  u1        uuid := gen_random_uuid();
  v_br      uuid;
  v_unit    uuid;
  v_p1      uuid;
  v_p2      uuid;
  v_p3      uuid;
  v_p4      uuid;
  v_session uuid;
  v_done    int;
  v_fail    text[] := array[]::text[];
  v_val     numeric;
  v_moves   int;
begin
  -- ── تجهيز ──────────────────────────────────────────────────────────
  insert into public.companies (id, name) values (c1, 't-stock-cost');
  insert into auth.users (id, email) values (u1, 'stockcost@test');
  insert into public.company_members (company_id, user_id, role, is_active)
    values (c1, u1, 'owner', true);

  insert into public.branches (company_id, name) values (c1, 'b1')
    returning id into v_br;
  insert into public.units (company_id, name) values (c1, 'قطعة')
    returning id into v_unit;

  insert into public.products (company_id, default_unit_id, name, cost_price)
    values (c1, v_unit, 'p1', 40) returning id into v_p1;
  insert into public.products (company_id, default_unit_id, name, cost_price)
    values (c1, v_unit, 'p2', 40) returning id into v_p2;
  insert into public.products (company_id, default_unit_id, name, cost_price)
    values (c1, v_unit, 'p3', 40) returning id into v_p3;
  insert into public.products (company_id, default_unit_id, name, cost_price)
    values (c1, v_unit, 'p4', 30) returning id into v_p4;

  -- p1: رصيد بمتوسط 55 — p3: رصيد بمتوسط 0 (الافتراضي) — p2: مفيش رصيد
  insert into public.inventory_balances
    (company_id, branch_id, product_id, quantity_on_hand, average_cost)
  values
    (c1, v_br, v_p1, 10, 55),
    (c1, v_br, v_p3, 4, 0);

  insert into public.stock_count_sessions (id, company_id, branch_id, status, created_by)
    values (gen_random_uuid(), c1, v_br, 'draft', u1)
    returning id into v_session;

  insert into public.stock_count_items
    (company_id, session_id, product_id, unit_id, expected_quantity, actual_quantity)
  values
    (c1, v_session, v_p1, v_unit, 10, 12),   -- +2
    (c1, v_session, v_p2, v_unit, 0, 5),     -- +5
    (c1, v_session, v_p3, v_unit, 4, 1),     -- -3
    (c1, v_session, v_p4, v_unit, 5, 5);     -- صفر فرق

  -- ── التشغيل كعضو عنده inventory.adjust ─────────────────────────────
  perform set_config('request.jwt.claim.sub', u1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', u1)::text, true);

  v_done := public.confirm_stock_count_session(v_session);

  -- ── 1) التكلفة على بنود الجرد ──────────────────────────────────────
  select unit_cost into v_val
    from public.stock_count_items
   where session_id = v_session and product_id = v_p1;
  if v_val is distinct from 55 then
    v_fail := v_fail || format('p1 (متوسط 55): اتوقع 55 وطلع %s', v_val);
  end if;

  select unit_cost into v_val
    from public.stock_count_items
   where session_id = v_session and product_id = v_p2;
  if v_val is distinct from 40 then
    v_fail := v_fail || format('p2 (من غير رصيد، سعر 40): اتوقع 40 وطلع %s', v_val);
  end if;

  select unit_cost into v_val
    from public.stock_count_items
   where session_id = v_session and product_id = v_p3;
  if v_val is distinct from 40 then
    v_fail := v_fail || format('p3 (متوسط 0، سعر 40): اتوقع 40 وطلع %s', v_val);
  end if;

  select unit_cost into v_val
    from public.stock_count_items
   where session_id = v_session and product_id = v_p4;
  if v_val is distinct from 30 then
    v_fail := v_fail || format('p4 (فرق صفر): اتوقع 30 وطلع %s', v_val);
  end if;

  -- ── 2) الحركات: ٣ حركات بس، وكل واحدة بتكلفتها ────────────────────
  select count(*) into v_moves
    from public.stock_movements
   where reference_type = 'stock_count' and reference_id = v_session;
  if v_moves <> 3 then
    v_fail := v_fail || format('عدد حركات التسوية اتوقع 3 وطلع %s', v_moves);
  end if;

  select unit_cost into v_val
    from public.stock_movements
   where reference_type = 'stock_count' and reference_id = v_session
     and product_id = v_p1;
  if v_val is distinct from 55 then
    v_fail := v_fail || format('حركة p1: اتوقع 55 وطلع %s', v_val);
  end if;

  select unit_cost into v_val
    from public.stock_movements
   where reference_type = 'stock_count' and reference_id = v_session
     and product_id = v_p2;
  if v_val is distinct from 40 then
    v_fail := v_fail || format('حركة p2: اتوقع 40 وطلع %s', v_val);
  end if;

  select unit_cost into v_val
    from public.stock_movements
   where reference_type = 'stock_count' and reference_id = v_session
     and product_id = v_p3;
  if v_val is distinct from 40 then
    v_fail := v_fail || format('حركة p3: اتوقع 40 وطلع %s', v_val);
  end if;

  -- ── 3) مفيش حركة للبند اللي مفيش فرق فيه ──────────────────────────
  select count(*) into v_moves
    from public.stock_movements
   where reference_type = 'stock_count' and reference_id = v_session
     and product_id = v_p4;
  if v_moves <> 0 then
    v_fail := v_fail || format('p4 مفيش فرق فيه بس اتعملت له %s حركة', v_moves);
  end if;

  if v_done <> 3 then
    v_fail := v_fail || format('الدالة رجّعت %s حركة، اتوقع 3', v_done);
  end if;

  if array_length(v_fail, 1) > 0 then
    raise exception E'فحوص الجرد فشلت:\n%', array_to_string(v_fail, E'\n')
      using errcode = 'P0001';
  end if;

  raise notice 'كل فحوص تكلفة الجرد عدّت (p1=55, p2=40, p3=40, p4=30)';
end;
$$;

rollback;
