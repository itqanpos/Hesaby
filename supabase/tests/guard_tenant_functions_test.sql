-- ============================================================================
-- Test      : guard_tenant_functions_test.sql
-- Purpose   : يثبت سلوك حارس company_members + فحص العضوية في دوال الشركة،
--             قبل وبعد ميجريشن 202612230002_guard_tenant_functions.
--
--             بيغطي:
--               • bootstrap: أول owner لشركة جديدة يعدّي
--               • platform admin يغيّر user_id يعدّي
--               • owner يغيّر user_id يعدّي
--               • admin (manager) يغيّر user_id يترفض
--               • تغيير role عادي بواسطة admin يعدّي زي الأول
--               • آخر owner يتنزّل يترفض
--               • مش owner يرقّي نفسه لـowner يترفض
--               • admin ينزّل owner يترفض
--               • دوال الشركة: مش عضو يترفض / عضو يعدّي
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f guard_tenant_functions_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * أي فحص بيفشل بيرمي exception (مش warning) في آخر التست.
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  c_new  uuid := gen_random_uuid();
  c1     uuid := gen_random_uuid();
  u_own  uuid := gen_random_uuid();
  u_own2 uuid := gen_random_uuid();
  u_adm  uuid := gen_random_uuid();
  u_cash uuid := gen_random_uuid();
  u_cash2 uuid := gen_random_uuid();
  u_out  uuid := gen_random_uuid();
  u_pa   uuid := gen_random_uuid();
  -- أهداف تغيير user_id (لازم يكونوا موجودين في auth.users عشان الـFK)
  u_x1   uuid := gen_random_uuid();
  u_x2   uuid := gen_random_uuid();
  u_x3   uuid := gen_random_uuid();
  v_fail text[] := '{}';
  v_ok   boolean;
  mid    uuid;
  v_inv  int;
  v_br   uuid;
  v_unit uuid;
  v_prod uuid;
begin
  -- ── تجهيز ──────────────────────────────────────────────────────────
  insert into public.companies(id, name) values (c_new,'t-new'), (c1,'t-c1');

  -- المستخدمين: company_members.user_id → auth.users(id)، فالFK لازم يتحقق
  insert into auth.users(id, email) values
    (u_own,'own@test'), (u_own2,'own2@test'), (u_adm,'adm@test'), (u_cash,'cash@test'), (u_cash2,'cash2@test'),
    (u_out,'out@test'), (u_pa,'pa@test'), (u_x1,'x1@test'), (u_x2,'x2@test'), (u_x3,'x3@test');

  -- فرع + وحدة + منتج: inventory_balances.branch_id NOT NULL ومفتاح المنتج مركّب
  insert into public.branches(company_id, name) values (c1,'b1') returning id into v_br;
  insert into public.units(company_id, name) values (c1,'u1') returning id into v_unit;
  insert into public.products(company_id, default_unit_id, name)
    values (c1, v_unit, 'p1') returning id into v_prod;

  -- الأعضاء: بنحقن كـservice (auth.uid() = null) فالحراس بتعدّي
  perform set_config('request.jwt.claim.sub','', true);
  perform set_config('request.jwt.claims','{}', true);
  insert into public.company_members(company_id,user_id,role) values
    (c1,u_own,'owner'), (c1,u_own2,'owner'), (c1,u_adm,'admin'), (c1,u_cash,'cashier'),
    (c1,u_cash2,'cashier');
  -- الأدمن: صلاحية «تغيير الأدوار» مش مسحوبة (الحارس بيسمح لما الصلاحية موجودة)
  update public.company_members
     set denied_permissions = array_remove(denied_permissions, 'members.roles')
   where company_id = c1 and user_id = u_adm;
  insert into public.profiles(user_id, is_platform_admin) values (u_pa, true)
    on conflict (user_id) do update set is_platform_admin = true;

  -- ── 1) bootstrap ───────────────────────────────────────────────────
  perform set_config('request.jwt.claim.sub', u_out::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_out)::text, true);
  insert into public.company_members(company_id,user_id,role) values (c_new,u_out,'owner');

  -- ── 2) platform admin يغيّر user_id ────────────────────────────────
  perform set_config('request.jwt.claim.sub', u_pa::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_pa)::text, true);
  update public.company_members set user_id = u_x1
   where company_id = c_new and role = 'owner';

  -- ── 3) owner يغيّر user_id ─────────────────────────────────────────
  perform set_config('request.jwt.claim.sub', u_own::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_own)::text, true);
  select id into mid from public.company_members where company_id=c1 and user_id=u_cash;
  update public.company_members set user_id = u_x2 where id = mid;

  -- ── 4) admin يغيّر user_id — مسموح (قرار محمد 239170873: المالك والأدمن) ──
  perform set_config('request.jwt.claim.sub', u_adm::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_adm)::text, true);
  begin
    -- الصف اللي المالك نقله في فحص ٣ بقى u_x2 — الأدمن بينقله تاني لـu_x3
    select id into mid from public.company_members where company_id=c1 and user_id=u_x2;
    update public.company_members set user_id = u_x3 where id = mid;
  exception when others then
    v_fail := array_append(v_fail, '4) admin مالوش يقدر يغيّر user_id: ' || sqlerrm);
  end;

  -- ── 4ب) عضو عادي (كاشير) يغيّر user_id — لازم يترفض ────────────────
  perform set_config('request.jwt.claim.sub', u_cash2::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_cash2)::text, true);
  v_ok := false;
  begin
    select id into mid from public.company_members where company_id=c1 and user_id=u_x3;
    update public.company_members set user_id = u_x2 where id = mid;
  exception when insufficient_privilege then v_ok := true;
  end;
  if not v_ok then v_fail := array_append(v_fail, '4ب) كاشير غيّر user_id ما اترفضش'); end if;

  -- ── 5) admin يغيّر role عادي — لازم يعدّي زي الأول ─────────────────
  perform set_config('request.jwt.claim.sub', u_adm::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_adm)::text, true);
  begin
    select id into mid from public.company_members where company_id=c1 and role='cashier' limit 1;
    update public.company_members set role='admin' where id=mid;
  exception when others then
    v_fail := array_append(v_fail, ('5) admin يغيّر role عادي اترفض: ' || sqlerrm));
  end;

  -- ── 6) آخر owner يتنزّل — لازم يترفض ──────────────────────────────
  perform set_config('request.jwt.claim.sub', u_own::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_own)::text, true);
  v_ok := false;
  begin
    update public.company_members set role='admin' where company_id=c1 and user_id=u_own2;
    update public.company_members set role='admin' where company_id=c1 and user_id=u_own;
  exception when check_violation then v_ok := true;
  end;
  if not v_ok then v_fail := array_append(v_fail, '6) آخر owner اتنزّل'); end if;

  -- ── 7) مش owner يرقّي نفسه لـowner — لازم يترفض ───────────────────
  perform set_config('request.jwt.claim.sub', u_adm::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_adm)::text, true);
  v_ok := false;
  begin
    update public.company_members set role='owner' where company_id=c1 and user_id=u_adm;
  exception when insufficient_privilege then v_ok := true;
  end;
  if not v_ok then v_fail := array_append(v_fail, '7) admin رقّى نفسه لـowner'); end if;

  -- ── 8) admin ينزّل owner — لازم يترفض ─────────────────────────────
  v_ok := false;
  begin
    update public.company_members set role='admin' where company_id=c1 and user_id=u_own2;
  exception when insufficient_privilege then v_ok := true;
  end;
  if not v_ok then v_fail := array_append(v_fail, '8) admin نزّل owner'); end if;

  -- ── 9) دوال الشركة: مش عضو يترفض / عضو يعدّي ─────────────────────
  perform set_config('request.jwt.claim.sub', u_out::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_out)::text, true);
  v_ok := false;
  begin
    perform public.next_sale_invoice_number(c1);
  exception when insufficient_privilege then v_ok := true;
  end;
  if not v_ok then v_fail := array_append(v_fail, '9) next_sale_invoice_number عدّى لمش عضو'); end if;

  insert into public.inventory_balances(company_id, branch_id, product_id, quantity_on_hand)
    values (c1, v_br, v_prod, 5);
  -- مش عضو: لازم يترفض (42501) ويسيب الصف مكانه
  v_ok := false;
  begin
    perform public.rebuild_inventory_balances(c1);
  exception when insufficient_privilege then v_ok := true;
  end;
  if not v_ok then v_fail := array_append(v_fail, '10) rebuild_inventory_balances عدّى لمش عضو'); end if;
  select count(*) into v_inv from public.inventory_balances where company_id = c1;
  if v_inv <> 1 then v_fail := array_append(v_fail, '10) rebuild_inventory_balances ممسحش لمش عضو'); end if;

  perform set_config('request.jwt.claim.sub', u_own::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',u_own)::text, true);
  begin
    perform public.next_sale_invoice_number(c1);
    perform public.next_sale_return_number(c1);
    perform public.gl_opening_balances(c1);
    perform public.gl_account_ledger(c1,'1000','2026-01-01','2026-12-31');
  exception when others then
    v_fail := array_append(v_fail, ('11) دوال الشركة فشلت لعضو حقيقي: ' || sqlerrm));
  end;

  if cardinality(v_fail) > 0 then
    raise exception 'guard_tenant_functions_test: % فحص فشل → %', cardinality(v_fail), array_to_string(v_fail, ' | ');
  end if;

  raise notice 'guard_tenant_functions_test: كل الفحوص عدّت';
end $$;

rollback;
