-- ============================================================================
-- 202612252200_guard_marks_followup.sql
--
-- ميجريشن متابعة بعد تنفيذ 1700 و1800 على الحي.
--
-- ليه: النسخة اللي اتنفّذت من 1700 كانت **من غير** تحويل `app.price_guard`
-- و`app.sale_created_here`، والنسخة اللي اتنفّذت من 1800 كانت نص
-- `202612211900` الحرفي (من غير إصلاح ترتيب زرع الديمو). الملف ده بيجيب
-- الاتنين على الحالة النهائية، من غير ما يلمس الملفين المتنفّذين.
--
-- اللي جوه:
--   ١) `hesaby_reset_demo`: حساب الخزنة بيتاخد من `treasuries.cash_account_id`
--      بدل «أول حساب نقدي»، والإدراج بـ`values`، وفشل واضح لو الافتتاحي
--      ماتسجلش، وتحقّق إن رصيد الخزنة ≥ 150,000 **قبل** أي مشتريات.
--   ٢) أربع دوال على علامات `hesaby_guard_marks` بدل إعدادات الجلسة:
--      `assert_sale_pricing` · `enforce_sale_item_price_guard` (price_guard)
--      `guard_sale_permissions` · `recompute_sale_balance_snapshot`
--      (sale_created:<sale_id> — مربوطة برقم الفاتورة، مش بالترانزاكشن كله).
--
-- بيعتمد على `public.hesaby_guard_marks` و`public.hesaby_guard_mark(text)`
-- اللي اتعملوا في 1700 المتنفّذ. مفيش أي تغيير على صفوف موجودة.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- ١) reset الديمو: ترتيب الزرع
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.hesaby_reset_demo()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  c_email constant text := 'demo@hesaby.app';
  c_pass  constant text := 'HesabyDemo2026';
  v_uid uuid;
  v_co uuid;
  v_branch uuid;
  v_wh uuid;
  v_products uuid[];
  v_prices numeric[];
  v_customers uuid[];
  v_suppliers uuid[];
  v_p record;
  v_s uuid;
  v_total numeric;
  v_paid numeric;
  v_cust uuid;
  v_rep uuid;
  v_rep_user uuid;
  v_items jsonb;
  v_treasury uuid;
  v_cash_account uuid;
  v_bal numeric;
  v_date timestamptz;
  i int; j int; k int; n int; m int; sku int := 0;
begin
  -- البيانات التجريبية بتتكتب بأسعار مش مبنية على تكلفة حقيقية؛ حارس السعر
  -- بيتقفل للـtransaction ده بس (بيرجع لوحده عند الـcommit).
  perform public.hesaby_guard_mark('price_guard');
  -- الحارس على حساب الديمو بيسمح بتغيير الباسورد من هنا بس
  perform public.hesaby_guard_mark('demo_seed');

  -- ============ 1) مستخدم الديمو ============
  select id into v_uid from auth.users where email = c_email;

  if v_uid is null then
    v_uid := gen_random_uuid();
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new
    ) values (
      '00000000-0000-0000-0000-000000000000', v_uid, 'authenticated', 'authenticated',
      c_email, extensions.crypt(c_pass, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      jsonb_build_object('full_name', 'أحمد', 'email_verified', true),
      now(), now(), '', '', '', ''
    );
    insert into auth.identities (id, user_id, provider, provider_id, identity_data, created_at, updated_at)
    values (gen_random_uuid(), v_uid, 'email', v_uid::text,
            jsonb_build_object('sub', v_uid::text, 'email', c_email, 'email_verified', true),
            now(), now());
  else
    update auth.users
       set encrypted_password = extensions.crypt(c_pass, extensions.gen_salt('bf')),
           email_confirmed_at = coalesce(email_confirmed_at, now()),
           banned_until = null,
           deleted_at = null,
           updated_at = now()
     where id = v_uid;
  end if;

  insert into public.profiles (user_id, full_name)
  values (v_uid, 'أحمد')
  on conflict (user_id) do update set full_name = excluded.full_name, updated_at = now();

  -- ============ 2) امسح شركة الديمو القديمة وابدأ من الأول ============
  -- حارس «آخر مالك» بيتوقف لحظة المسح: الشركة كلها بتتمسح، مش العضوية بس.
  select company_id into v_co
    from public.company_members
   where user_id = v_uid and role = 'owner'
   limit 1;

  if v_co is not null then
    -- الحراس دي بتمنع حذف الفواتير/المشتريات نهائيًا (صح في التشغيل العادي).
    -- هنا بنمسح شركة الديمو كلها، فبنوقفهم لحظة المسح جوّه نفس المعاملة.
    alter table public.company_members disable trigger trg_company_members_guard_owner;
    alter table public.sales            disable trigger trg_sales_block_delete;
    alter table public.purchases        disable trigger trg_purchases_block_delete;
    alter table public.sale_returns     disable trigger trg_sale_returns_block_delete;
    alter table public.purchase_items   disable trigger trg_purchase_items_guard_mutation;
    alter table public.sale_items       disable trigger trg_sale_items_guard_mutation;
    alter table public.sale_return_items disable trigger trg_sale_return_items_guard_mutation;
    alter table public.employee_salaries disable trigger trg_prevent_unpay_paid_salary;

    -- مسح الشركة بينزل بالكاسكيد على كل الجداول اللي عليها
  -- `references companies(id) on delete cascade`. الحاجتين اللي مش كده:
  --   * `cash_guard_document_delete` بيرفض مسح مستند عليه حركة نقدية —
  --     الحارس نفسه مش بنلمسه، بنمسح حركات الكاش بتاعة شركة الديمو الأول.
  --   * `purchase_returns` و`purchase_return_items` (202612120043) عندهم
  --     `references companies(id)` من غير كاسكيد، فمش بينزلوا مع الشركة.
  -- كل ده مقصور على v_co وجوه نفس المعاملة.
  delete from public.cash_transactions     where company_id = v_co;
  delete from public.purchase_return_items where company_id = v_co;
  delete from public.purchase_returns      where company_id = v_co;
  delete from public.companies where id = v_co;

    alter table public.company_members enable trigger trg_company_members_guard_owner;
    alter table public.sales            enable trigger trg_sales_block_delete;
    alter table public.purchases        enable trigger trg_purchases_block_delete;
    alter table public.sale_returns     enable trigger trg_sale_returns_block_delete;
    alter table public.purchase_items   enable trigger trg_purchase_items_guard_mutation;
    alter table public.sale_items       enable trigger trg_sale_items_guard_mutation;
    alter table public.sale_return_items enable trigger trg_sale_return_items_guard_mutation;
    alter table public.employee_salaries enable trigger trg_prevent_unpay_paid_salary;
    v_co := null;
  end if;

  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  v_co := public.create_my_company('سوبر ماركت الأمانة');
  perform set_config('request.jwt.claims', '', true);

  -- ============ 3) بيانات الشركة ============
  update public.companies
     set legal_name            = 'سوبر ماركت الأمانة للتجارة',
         phone                 = '01001234567',
         email                 = c_email,
         address               = 'شارع الجمهورية، المنصورة، الدقهلية',
         tax_number            = '512-884-903',
         commercial_register   = '17422',
         subscription_status   = 'active',
         plan_id               = 'pro',
         billing_cycle         = 'yearly',
         subscribed_until      = now() + interval '5 years',
         subscription_started_at = now() - interval '90 days',
         trial_ends_at         = now() + interval '5 years',
         max_users             = 10,
         max_branches          = 3,
         updated_at            = now()
   where id = v_co;

  select id into v_branch from public.branches where company_id = v_co order by created_at limit 1;
  update public.branches
     set code = 'BR-01',
         address = 'شارع الجمهورية، المنصورة',
         phone = '01001234567'
   where id = v_branch;

  insert into public.warehouses (company_id, branch_id, name, kind)
  values (v_co, v_branch, 'المخزن الرئيسي', 'main')
  returning id into v_wh;

  -- خزنة الفرع الرئيسي: عليها الحركة النقدية، ومنها بتتحمّل عهدة المندوب.
  --
  -- `trg_companies_seed_cash` على إدخال الشركة بينشئ الحساب النقدي والخزنة،
  -- و`treasuries_cash_account_unique` بيمنع خزنة تانية على نفس الحساب. الاختيار
  -- هنا بمعيار صريح (`type='cash'` و`kind='main'`) مش «أول صف بالترتيب»، ولو
  -- مفيش حساب نقدي بنعمله — عشان الافتتاحي ما يضيعش ويطلع لنا خزنة سالبة.
  -- نفس منطق `_seed_main_treasury`: الحساب النقدي بيتاخد **من الخزنة نفسها**
  -- (`treasuries.cash_account_id`)، مش «أول حساب نقدي في الشركة» — الشركات
  -- الحقيقية عندها حسابات عهدة مناديب من نوع `cash` كمان، و`limit 1` كان
  -- ممكن يحط الافتتاحي في حساب عهدة مندوب.
  select t.id, t.cash_account_id
    into v_treasury, v_cash_account
    from public.treasuries t
   where t.company_id = v_co and t.kind = 'main'
   order by t.created_at
   limit 1;

  if v_treasury is null then
    insert into public.cash_accounts (company_id, name, type)
    values (v_co, 'الخزنة النقدية', 'cash')
    returning id into v_cash_account;

    insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id)
    values (v_co, v_branch, 'خزنة الفرع الرئيسي', 'main', v_cash_account)
    returning id into v_treasury;

  elsif v_cash_account is null then
    raise exception 'DEMO_SEED_FAILED: الخزنة الرئيسية % من غير حساب نقدي', v_treasury;
  end if;

  -- ============ 4) وحدات و تصنيفات ============
  insert into public.units (company_id, name, symbol) values
    (v_co, 'قطعة', 'قطعة'),
    (v_co, 'كرتونة', 'كرتونة'),
    (v_co, 'كيلو', 'كجم');

  insert into public.categories (company_id, name, sort_order) values
    (v_co, 'بقالة', 1),
    (v_co, 'مشروبات', 2),
    (v_co, 'ألبان وأجبان', 3),
    (v_co, 'منظفات', 4),
    (v_co, 'مخبوزات وحلويات', 5);

  -- ============ 5) الأصناف ============
  for v_p in
    select * from (values
      ('أرز مصري ١ كجم',        'بقالة',          'كيلو',  27.00,  32.00, 15),
      ('سكر أبيض ١ كجم',        'بقالة',          'كيلو',  30.00,  34.00, 15),
      ('مكرونة ٤٠٠ جم',          'بقالة',          'قطعة',  11.00,  14.00, 20),
      ('عدس أصفر ١ كجم',        'بقالة',          'كيلو',  45.00,  52.00, 10),
      ('زيت عباد الشمس ١ لتر',   'بقالة',          'قطعة',  70.00,  78.00, 12),
      ('شاي العروسة ١٠٠ فتلة',   'بقالة',          'قطعة',  40.00,  46.00, 10),
      ('نسكافيه ١٠٠ جم',        'بقالة',          'قطعة',  85.00,  95.00,  6),
      ('صلصة طماطم ٣٢٠ جم',     'بقالة',          'قطعة',   9.00,  12.00, 18),
      ('دقيق فاخر ١ كجم',       'بقالة',          'كيلو',  22.00,  26.00, 12),
      ('كوكاكولا ١.٥ لتر',      'مشروبات',        'قطعة',  21.00,  25.00, 24),
      ('بيبسي ١ لتر',           'مشروبات',        'قطعة',  18.00,  22.00, 24),
      ('عصير جهينة ١ لتر',      'مشروبات',        'قطعة',  16.00,  20.00, 18),
      ('مياه معدنية ١.٥ لتر',    'مشروبات',        'قطعة',   5.00,   7.00, 30),
      ('شاي ليبتون ٢٥٠ جم',     'مشروبات',        'قطعة',  50.00,  58.00,  8),
      ('لبن جهينة ١ لتر',       'ألبان وأجبان',   'قطعة',  33.00,  38.00, 12),
      ('زبادي ١٧٠ جم',          'ألبان وأجبان',   'قطعة',   6.00,   8.00, 24),
      ('جبنة بيضاء ٥٠٠ جم',     'ألبان وأجبان',   'قطعة',  65.00,  75.00,  8),
      ('جبنة رومي (كيلو)',      'ألبان وأجبان',   'كيلو', 290.00, 330.00,  5),
      ('بيض طبق ٣٠ بيضة',       'ألبان وأجبان',   'قطعة', 165.00, 185.00, 10),
      ('صابون سائل ١ لتر',      'منظفات',         'قطعة',  45.00,  55.00,  8),
      ('كلور ١ لتر',            'منظفات',         'قطعة',  14.00,  18.00, 10),
      ('مسحوق غسيل ٣ كجم',      'منظفات',         'قطعة', 160.00, 185.00,  6),
      ('معجون أسنان ١٠٠ مل',    'منظفات',         'قطعة',  28.00,  35.00,  8),
      ('توست أبيض',             'مخبوزات وحلويات','قطعة',  23.00,  28.00, 10),
      ('بسكويت شاي',            'مخبوزات وحلويات','قطعة',  12.00,  15.00, 20),
      ('كرواسون بالشوكولاتة',   'مخبوزات وحلويات','قطعة',   7.00,  10.00, 15)
    ) as t(pname, cat, unit, cost, price, minstock)
  loop
    sku := sku + 1;
    insert into public.products (
      company_id, category_id, default_unit_id, name, sku, barcode,
      cost_price, selling_price, min_stock
    ) values (
      v_co,
      (select id from public.categories where company_id = v_co and name = v_p.cat),
      (select id from public.units where company_id = v_co and name = v_p.unit),
      v_p.pname,
      'SKU-' || lpad(sku::text, 4, '0'),
      '62210' || lpad((100000 + sku)::text, 8, '0'),
      v_p.cost, v_p.price, v_p.minstock
    );
  end loop;

  -- ============ 6) الموردين والعملاء ============
  insert into public.suppliers (company_id, name, code, phone, address) values
    (v_co, 'شركة النيل للمشروبات',      'SUP-01', '01023456789', 'المنطقة الصناعية، طلخا'),
    (v_co, 'مزارع الدلتا للألبان',      'SUP-02', '01112345678', 'طريق المنصورة - ميت غمر'),
    (v_co, 'الجملة الحديثة للمنظفات',   'SUP-03', '01234567891', 'سوق الجملة، المنصورة'),
    (v_co, 'مخبز السنطة',               'SUP-04', '01098765432', 'السنطة، الغربية');

  insert into public.customers (company_id, name, code, phone, address) values
    (v_co, 'مطعم الشرق',                'CUS-01', '01011112222', 'شارع الجمهورية، المنصورة'),
    (v_co, 'كافيه النخيل',              'CUS-02', '01122223333', 'شارع قناة السويس، المنصورة'),
    (v_co, 'بقالة الحاج سيد',           'CUS-03', '01233334444', 'المشاية، المنصورة'),
    (v_co, 'سوبر ماركت الوفاء',         'CUS-04', '01044445555', 'طلخا'),
    (v_co, 'مدرسة النور الخاصة',        'CUS-05', '01155556666', 'شارع الجيش، المنصورة'),
    (v_co, 'ورشة الأمل للنجارة',        'CUS-06', '01266667777', 'المنطقة الصناعية'),
    (v_co, 'أ. محمود عبد الرحمن',       'CUS-07', '01077778888', 'شارع بورسعيد'),
    (v_co, 'شركة الأمانة للتوزيع',      'CUS-08', '01188889999', 'ميت غمر');

  select array_agg(id order by name), array_agg(selling_price order by name)
    into v_products, v_prices
    from public.products where company_id = v_co;
  select array_agg(id order by name) into v_customers from public.customers where company_id = v_co;
  select array_agg(id order by name) into v_suppliers from public.suppliers where company_id = v_co;

  n := array_length(v_products, 1);
  m := array_length(v_customers, 1);

  -- ============ 6ب) مندوب المبيعات ============
  -- مندوب بيدخل من تطبيق المندوب (مش عضو في تطبيق المحل)، واسمه بيظهر
  -- في صفحة الفريق وفي تقارير المندوبين.
  select id into v_rep_user from auth.users where email = 'khaled01@hesaby.local';
  if v_rep_user is null then
    v_rep_user := gen_random_uuid();
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new
    ) values (
      '00000000-0000-0000-0000-000000000000', v_rep_user, 'authenticated', 'authenticated',
      'khaled01@hesaby.local', extensions.crypt('HesabyDemo2026', extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      jsonb_build_object('full_name', 'خالد إبراهيم', 'email_verified', true),
      now(), now(), '', '', '', ''
    );
    insert into auth.identities (id, user_id, provider, provider_id, identity_data, created_at, updated_at)
    values (gen_random_uuid(), v_rep_user, 'email', v_rep_user::text,
            jsonb_build_object('sub', v_rep_user::text, 'email', 'khaled01@hesaby.local', 'email_verified', true),
            now(), now());
  end if;

  update auth.users
     set encrypted_password = extensions.crypt('HesabyDemo2026', extensions.gen_salt('bf')),
         email_confirmed_at = coalesce(email_confirmed_at, now()),
         updated_at = now()
   where id = v_rep_user;

  insert into public.profiles (user_id, full_name)
  values (v_rep_user, 'خالد إبراهيم')
  on conflict (user_id) do update set full_name = excluded.full_name, updated_at = now();

  -- تطبيق المندوب بيقرأ العضوية الأول (company_members) وبعدها sales_reps،
  -- فالمندوب لازم يكون عضو نشط في الشركة بكود دخول شغّال.
  insert into public.company_members (company_id, user_id, role)
  values (v_co, v_rep_user, 'cashier')
  on conflict (company_id, user_id) do nothing;

  insert into public.sales_reps (
    company_id, user_id, rep_type, branch_id, employee_code, phone, region, is_active
  ) values (
    v_co, v_rep_user, 'custody', v_branch, 'khaled01', '01198765432', 'المنصورة وطلخا', true
  )
  on conflict (company_id, user_id) do update
    set is_active = true, updated_at = now()
  returning id into v_rep;

  -- ============ 7) مشتريات (بضاعة افتتاحية) ============
  -- الحركات النقدية القديمة مش مربوطة بوردية مفتوحة، فبنوقف حارس الوردية هنا بس.
  -- العلامة عمرها الترانزاكشن كله (مفيش «on» تاني)، وده مقبول: الزرع كله
  -- في ترانزاكشن واحد وبينتهي قبل أي عملية تانية.
  perform public.hesaby_guard_mark('cash_shift_guard');

  -- رصيد افتتاحي للخزنة، عشان الدرج يبدأ موجب زي أي محل شغال.
  --
  -- الإدراج بـ`values` بحساب وخزنة صريحين: الشكل القديم
  -- (`insert ... select from cash_accounts ... limit 1`) كان ممكن يختار حساب
  -- تاني أو ميعملش صف خالص، وبعدها ٧٨ ألف مشتريات بتتخصم من خزنة صفر → سالبة
  -- → استدعاء العهدة يفشل بـ«المتاح -6,052». ده عين عيب #706 في مسار الزرع.
  insert into public.cash_transactions (
    company_id, branch_id, account_id, treasury_id, direction, amount,
    source_type, notes, recorded_by
  ) values (
    v_co, v_branch, v_cash_account, v_treasury, 'in', 150000, 'opening',
    'رصيد افتتاحي للخزنة', v_uid
  );

  if not found then
    raise exception 'DEMO_SEED_FAILED: الرصيد الافتتاحي للخزنة ماتسجلش';
  end if;

  -- تحقق صريح قبل أي حركة تانية: لو الخزنة مش واخدة الافتتاحي، منكمّلش.
  select tb.balance into v_bal
    from public.treasury_balances tb
   where tb.treasury_id = v_treasury;

  if coalesce(v_bal, 0) < 150000 then
    raise exception 'DEMO_SEED_FAILED: رصيد الخزنة بعد الافتتاحي % والمفروض 150000',
      coalesce(v_bal, 0);
  end if;

  for k in 1..6 loop
    insert into public.purchases (
      company_id, branch_id, supplier_id, invoice_number, purchase_date,
      status, created_by, payment_method
    ) values (
      v_co, v_branch, v_suppliers[1 + ((k - 1) % array_length(v_suppliers, 1))],
      'PO-' || (1000 + k), current_date - (34 - k * 5), 'draft', v_uid, 'cash'
    ) returning id into v_s;

    for i in 1..n loop
      if ((i - 1) % 6) = (k - 1) then
        insert into public.purchase_items (
          company_id, purchase_id, product_id, unit_id, quantity, unit_cost, line_total
        )
        select v_co, v_s, p.id, p.default_unit_id,
               40 + ((i * k) % 45), p.cost_price, 0
          from public.products p where p.id = v_products[i];
      end if;
    end loop;

    select total into v_total from public.purchases where id = v_s;
    update public.purchases set status = 'confirmed', paid_amount = v_total where id = v_s;
  end loop;

  -- ============ 7ب) عهدة المندوب (بضاعة + نقدية) ============
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform public.admin_grant_rep_custody(v_co, v_rep);

  select jsonb_agg(jsonb_build_object('product_id', t.id, 'quantity', t.qty))
    into v_items
    from (select id, 25 as qty
            from public.products
           where company_id = v_co
           order by name
           limit 10) t;

  perform public.custody_transfer_stock(v_co, v_rep, 'assign', v_items, 'تحميل عهدة بداية الشهر');
  perform public.custody_transfer_cash(v_co, v_rep, 'assign', 2500, 'عهدة نقدية لتحصيل العملاء');
  perform set_config('request.jwt.claims', '', true);

  -- ============ 8) مبيعات آخر ٣ أسابيع ============
  for k in 1..54 loop
    -- التواريخ طالعة من الأقدم للأحدث، عشان أرقام الفواتير تطلع متسلسلة
    v_date := now()
              - make_interval(days  => greatest(0, 20 - ((k * 21) / 55)),
                              hours => (k % 4),
                              mins  => ((k * 7) % 60));
    v_cust := case when k % 3 = 0 then v_customers[1 + (k % m)] else null end;

    insert into public.sales (
      company_id, branch_id, customer_id, sale_date, status, created_by, sales_rep_id
    ) values (
      v_co, v_branch, v_cust, v_date, 'draft', v_uid,
      case when k % 4 = 0 then v_rep else null end
    )
    returning id into v_s;

    for j in 1..(1 + (k % 3)) loop
      -- فاتورة المندوب بتتخصم من عهدته، فبتتباع من أول ١٠ أصناف المحمّلة
      if k % 4 = 0 then
        i := 1 + ((k * 7 + j * 11) % 10);
      else
        i := 1 + ((k * 7 + j * 11) % n);
      end if;
      insert into public.sale_items (
        company_id, sale_id, product_id, unit_id, quantity, unit_price, line_total
      )
      select v_co, v_s, p.id, p.default_unit_id,
             case when k % 4 = 0 then 1 + ((k + j) % 2) else 1 + ((k + j) % 4) end,
             v_prices[i], 0
        from public.products p where p.id = v_products[i];
    end loop;

    select total into v_total from public.sales where id = v_s;

    if v_cust is null then
      v_paid := v_total;
      insert into public.sale_payments (company_id, sale_id, amount, payment_method, created_by)
      values (v_co, v_s, v_paid, 'cash', v_uid);
    else
      v_paid := round(v_total * (case when k % 2 = 0 then 0.4 else 0.7 end), 2);
      insert into public.sale_payments (company_id, sale_id, amount, payment_method, created_by)
      values (v_co, v_s, v_paid, case when k % 4 = 0 then 'card' else 'cash' end, v_uid);
    end if;

    update public.sales set status = 'confirmed', paid_amount = v_paid where id = v_s;
  end loop;

  -- ============ 9) مرتجعين ============
  for k in 1..2 loop
    select s.id, s.customer_id into v_s, v_cust
      from public.sales s
     where s.company_id = v_co and s.status = 'confirmed'
     order by s.sale_date desc
     offset (k - 1) limit 1;

    insert into public.sale_returns (
      company_id, branch_id, sale_id, customer_id, return_date, status,
      refund_method, created_by, notes
    ) values (
      v_co, v_branch, v_s, v_cust, current_date - (k * 2), 'draft',
      'cash', v_uid, 'مرتجع من العميل'
    ) returning id into v_wh;  -- v_wh مستخدم كمتغير مؤقت هنا

    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total
    )
    select v_co, v_wh, si.id, si.product_id, si.unit_id, 1, si.unit_price, 0
      from public.sale_items si where si.sale_id = v_s limit 1;

    update public.sale_returns set status = 'confirmed' where id = v_wh;
  end loop;

  -- ============ 9ب) زيارات المندوب ============
  insert into public.sales_rep_visits (
    company_id, sales_rep_id, customer_id, visit_date, purpose, notes,
    latitude, longitude, client_uuid
  )
  select v_co, v_rep, c.id,
         now() - make_interval(days => (g.n % 12), hours => (g.n % 7)),
         'general',
         case when g.n % 3 = 0 then 'تحصيل ومتابعة الرصيد' else 'زيارة دورية وعرض الأصناف الجديدة' end,
         31.0400 + (g.n * 0.0007), 31.3800 + (g.n * 0.0009), gen_random_uuid()
    from generate_series(1, 9) as g(n)
    join public.customers c on c.id = v_customers[1 + (g.n % m)];

  -- ============ 9ج) الموظفين والرواتب والسلف ============
  insert into public.employees (
    company_id, full_name, phone, position, hire_date, base_salary, is_active, created_by
  ) values
    (v_co, 'أحمد فتحي',      '01012345678', 'كاشير',              current_date - 420, 6500, true, v_uid),
    (v_co, 'محمود عبد العال', '01123456789', 'أمين مخزن',           current_date - 300, 7000, true, v_uid),
    (v_co, 'خالد إبراهيم',    '01198765432', 'مندوب مبيعات',        current_date - 210, 6000, true, v_uid),
    (v_co, 'نهى سامي',        '01234567890', 'محاسبة',              current_date - 150, 8000, true, v_uid),
    (v_co, 'سيد الشربيني',    '01098765432', 'عامل تحميل وتغليف',   current_date -  95, 5000, true, v_uid);

  insert into public.employee_salaries (
    company_id, employee_id, salary_month, base_amount, bonuses, deductions,
    advances_deducted, net_amount, payment_method, paid_at, created_by
  )
  select v_co, e.id, (date_trunc('month', now()) - interval '1 month')::date,
         e.base_salary, 0, 0, 0, e.base_salary, 'cash',
         (date_trunc('month', now()) - interval '1 day' + interval '10 hours'), v_uid
    from public.employees e
   where e.company_id = v_co;

  insert into public.employee_advances (
    company_id, employee_id, amount, remaining_amount, advance_date, reason, status, created_by
  )
  select v_co, e.id, a.amt, a.amt, current_date - a.days_ago, a.reason, 'open', v_uid
    from public.employees e
    join (values ('أحمد فتحي', 500.00, 9, 'سلفة شخصية'),
                 ('سيد الشربيني', 300.00, 4, 'سلفة ظروف طارئة')) as a(name, amt, days_ago, reason)
      on a.name = e.full_name
   where e.company_id = v_co;

  -- ============ 10) مصاريف ============
  insert into public.expenses (
    company_id, branch_id, description, amount, expense_date, payment_method, created_by
  ) values
    (v_co, v_branch, 'إيجار المحل — الشهر الماضي',      4500.00, current_date - 26, 'cash', v_uid),
    (v_co, v_branch, 'فاتورة كهرباء',                   860.00, current_date - 18, 'cash', v_uid),
    (v_co, v_branch, 'فاتورة إنترنت',                   320.00, current_date - 12, 'cash', v_uid),
    (v_co, v_branch, 'نقل بضاعة من سوق الجملة',         400.00, current_date -  9, 'cash', v_uid),
    (v_co, v_branch, 'صيانة ثلاجة العرض',               650.00, current_date -  5, 'cash', v_uid),
    (v_co, v_branch, 'أكياس وشنط تغليف',                280.00, current_date -  2, 'cash', v_uid);

  -- صنفين قربوا يخلصوا، عشان شاشة «قارب على النفاد» تبقى ليها معنى
  update public.products p
     set min_stock = ib.quantity_on_hand + 4
    from public.inventory_balances ib
   where ib.product_id = p.id
     and ib.company_id = v_co
     and p.name in ('جبنة رومي (كيلو)', 'نسكافيه ١٠٠ جم');

  -- حركات الكاش اللي جاية من المشتريات والمصاريف والرواتب مش بتربط خزنة،
  -- فبنربطها بخزنة الفرع عشان رصيد الخزنة ورصيد الحساب يبقوا نفس الرقم.
  update public.cash_transactions
     set treasury_id = v_treasury
   where company_id = v_co
     and treasury_id is null;

  -- ============ 11) وردية مفتوحة النهاردة ============
  insert into public.shifts (
    company_id, branch_id, cashier_id, user_id, opened_at,
    opening_balance, opening_float, status, business_date
  ) values (
    v_co, v_branch, v_uid, v_uid, now() - interval '2 hours',
    500.00, 500.00, 'open', (now() at time zone 'Africa/Cairo')::date
  );

  return v_co;
end;
$function$;

-- ----------------------------------------------------------------------------
-- ٢) حارس أرضية السعر: app.price_guard
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.assert_sale_pricing(p_sale_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company  uuid;
  v_branch   uuid;
  v_status   text;
  v_discount numeric;
  v_subtotal numeric;
  v_ratio    numeric := 1;
  v_line     record;
  v_floor    numeric;
  v_effective numeric;
  v_is_manager boolean;
begin
  -- كان current_setting('app.price_guard')، وأي عميل authenticated يقدر
  -- يعمله set_config ويبيع بأقل من التكلفة. بقى علامة في hesaby_guard_marks.
  if exists (select 1 from public.hesaby_guard_marks m
              where m.tx = pg_current_xact_id() and m.purpose = 'price_guard') then
    return;
  end if;

  select s.company_id, s.branch_id, s.status, coalesce(s.discount, 0)
    into v_company, v_branch, v_status, v_discount
    from public.sales s
   where s.id = p_sale_id;

  if v_company is null or v_status = 'cancelled' then
    return;
  end if;

  select coalesce(sum(si.line_total), 0)
    into v_subtotal
    from public.sale_items si
   where si.sale_id = p_sale_id;

  if v_subtotal <= 0 then
    return;
  end if;

  v_ratio := (v_subtotal - v_discount) / v_subtotal;
  v_is_manager := public.has_company_role(v_company, array['owner', 'admin', 'manager']);

  for v_line in
    select si.product_id,
           si.unit_id,
           si.unit_price,
           coalesce(p.selling_price, 0) * coalesce(pu.conversion_factor, 1) as catalogue,
           coalesce(nullif(ib.average_cost, 0), p.cost_price, 0) * coalesce(pu.conversion_factor, 1) as cost
      from public.sale_items si
      join public.products p
        on p.id = si.product_id
       and p.company_id = si.company_id
      left join public.product_units pu
        on pu.product_id = si.product_id
       and pu.company_id = si.company_id
       and pu.unit_id = si.unit_id
      left join public.inventory_balances ib
        on ib.product_id = si.product_id
       and ib.company_id = si.company_id
       and ib.branch_id  = v_branch
     where si.sale_id = p_sale_id
  loop
    v_floor := least(v_line.catalogue, v_line.cost);
    v_effective := v_line.unit_price * v_ratio;

    if v_floor > 0 and v_effective < v_floor - 0.005 then
      if not v_is_manager then
        raise exception 'PRICE_BELOW_FLOOR: السعر بعد الخصم % أقل من الحد المسموح % (التكلفة %) (product=%)',
          to_char(v_effective, 'FM999999990.00'),
          to_char(v_floor, 'FM999999990.00'),
          to_char(v_line.cost, 'FM999999990.00'),
          v_line.product_id
          using errcode = 'P0001';
      end if;

      insert into public.audit_logs (
        actor_user_id, action, entity_type, entity_id, reason,
        before_state, after_state, metadata
      )
      values (
        auth.uid(),
        'sale_price_below_cost',
        'sale',
        p_sale_id,
        (select nullif(btrim(coalesce(s.notes, '')), '') from public.sales s where s.id = p_sale_id),
        jsonb_build_object('floor', v_floor, 'cost', v_line.cost, 'catalogue', v_line.catalogue),
        jsonb_build_object('effective_price', v_effective, 'unit_price', v_line.unit_price, 'discount_ratio', v_ratio),
        jsonb_build_object(
          'company_id', v_company,
          'branch_id', v_branch,
          'product_id', v_line.product_id,
          'unit_id', v_line.unit_id,
          'approved_by_role', 'manager'
        )
      );
    end if;
  end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_sale_item_price_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_branch_id uuid;
begin
  -- استثناء مقصود للترحيل والاستيراد والبيانات التجريبية — بعلامة في
  -- hesaby_guard_marks بدل current_setting('app.price_guard') اللي أي عميل
  -- authenticated كان يقدر يحطه.
  if exists (select 1 from public.hesaby_guard_marks m
              where m.tx = pg_current_xact_id() and m.purpose = 'price_guard') then
    return new;
  end if;

  select s.branch_id into v_branch_id
    from public.sales s
   where s.id = new.sale_id;

  -- فاتورة مش موجودة: المفتاح الأجنبي هو اللي يرفض، مش إحنا.
  if v_branch_id is null then
    return new;
  end if;

  perform public.assert_sale_item_price_floor(
    new.company_id, new.product_id, new.unit_id, new.unit_price, v_branch_id
  );

  return new;
end;
$function$;

-- ----------------------------------------------------------------------------
-- ٣) صلاحيات تعديل الفاتورة: app.sale_created_here
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_sale_permissions()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company      uuid;
  v_created_here boolean;
begin
  v_company := new.company_id;

  -- خدمة أو سكربت أو ترحيل: مفيش هوية JWT، مش شغلنا.
  if auth.uid() is null then
    return new;
  end if;

  -- مش عضو نشط: RLS أو حارس الـRPC هو اللي بيحكم.
  if not public.is_company_member(v_company) then
    return new;
  end if;

  -- INSERT: الفحص في سياسة الجدول (sales.create). التريجر بيسجّل بس إن الصف
  -- اتولد في المعاملة دي، عشان تحديث paid_amount اللي create_sale_draft
  -- بيعمله بعد الإدخال مباشرةً يتفهم كجزء من الإنشاء مش كتعديل مسودة.
  if tg_op = 'INSERT' then
    -- كان set_config('app.sale_created_here', ...). العلامة مربوطة برقم
    -- الفاتورة نفسها، فمش بتفتح الباب لفاتورة تانية في نفس الترانزاكشن.
    perform public.hesaby_guard_mark('sale_created:' || new.id::text);
    return new;
  end if;

  -- ------------------------------------------------------------------ UPDATE
  if new.status is distinct from old.status then
    if new.status = 'confirmed' and old.status = 'draft' then
      if not public.has_permission(v_company, 'sales.confirm') then
        raise exception 'تأكيد الفواتير مسحوب من حسابك (sales.confirm). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    elsif new.status = 'cancelled' and old.status = 'confirmed' then
      if not public.has_permission(v_company, 'sales.cancel') then
        raise exception 'إلغاء فاتورة مؤكدة مسحوب من حسابك (sales.cancel). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    elsif new.status = 'cancelled' and old.status = 'draft' then
      if not public.has_permission(v_company, 'sales.delete') then
        raise exception 'مسح مسودة فاتورة مسحوب من حسابك (sales.delete). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    end if;
    -- أي انتقال تاني بيرفضه trg_sales_apply_status_change برسالته هو.
    return new;
  end if;

  -- أي تعديل من غير تغيير حالة = تعديل فاتورة → sales.edit. ده نفس اللي
  -- سياسة sales.update على اللايف كانت بتفرضه، فمفيش أي توسيع.
  -- الاستثناء الوحيد: التحديثات اللي بتحصل في نفس معاملة إنشاء الفاتورة
  -- (paid_amount اللي create_sale_draft بيزامنه، وإعادة حساب الإجماليات من
  -- بنود لسه بتتكتب).
  v_created_here := exists (
    select 1 from public.hesaby_guard_marks m
     where m.tx = pg_current_xact_id()
       and m.purpose = 'sale_created:' || old.id::text
  );
  if not v_created_here
     and not public.has_permission(v_company, 'sales.edit') then
    raise exception 'تعديل فاتورة مسحوب من حسابك (sales.edit). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.recompute_sale_balance_snapshot(p_sale_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_sale         public.sales%rowtype;
  v_prev         numeric;
  v_legs         numeric;
  v_balance_paid numeric;
  v_fig          record;
begin
  select * into v_sale from public.sales where id = p_sale_id;
  if v_sale.id is null
     or v_sale.status <> 'confirmed'
     or v_sale.customer_id is null then
    return;
  end if;

  -- الرصيد السابق: نفس مصادر 150111 بالحرف (مبيعات + دفعات عملاء + مرتجعات
  -- إشعار دائن + تعديلات رصيد)، مع استبعاد دفعة الرصيد بتاعة الفاتورة دي نفسها
  -- عشان ما تتحسبش مرتين (مرة في الرصيد السابق ومرة في المدفوع).
  select coalesce(sum(x.effect), 0)
    into v_prev
    from (
      select (s.total - s.paid_amount)::numeric as effect
        from public.sales s
       where s.customer_id = v_sale.customer_id
         and s.status = 'confirmed'
         and s.sale_date < v_sale.sale_date
      union all
      select (-p.amount)::numeric
        from public.customer_payments p
       where p.customer_id = v_sale.customer_id
         and p.created_at < v_sale.sale_date
         and (v_sale.client_uuid is null
              or p.client_uuid is distinct from v_sale.client_uuid)
      union all
      select (-r.total)::numeric
        from public.sale_returns r
       where r.customer_id = v_sale.customer_id
         and r.status = 'confirmed'
         and r.refund_method = 'credit_note'
         and r.return_date::timestamptz < v_sale.sale_date
      union all
      select (a.amount)::numeric
        from public.customer_balance_adjustments a
       where a.customer_id = v_sale.customer_id
         and a.created_at < v_sale.sale_date
    ) x;

  select coalesce(sum(sp.amount), 0)
    into v_legs
    from public.sale_payments sp
   where sp.sale_id = p_sale_id;
  -- فاتورة قديمة اتدفعت من غير أرجل: paid_amount هو المصدر.
  if v_legs = 0 then
    v_legs := coalesce(v_sale.paid_amount, 0);
  end if;

  -- سداد الرصيد القديم اللي اتسجل كدفعة مستقلة لنفس البيعة (نفس client_uuid).
  select coalesce(sum(cp.amount), 0)
    into v_balance_paid
    from public.customer_payments cp
   where v_sale.client_uuid is not null
     and cp.client_uuid = v_sale.client_uuid;

  select * into v_fig
    from public.sale_snapshot_figures(v_prev, v_sale.total, v_legs, v_balance_paid);

  -- guard_sale_permissions (BEFORE INSERT OR UPDATE على sales) بيعتبر أي
  -- تحديث من غير تغيير حالة «تعديل فاتورة» وبيطلب sales.edit — إلا لو فيه علامة
  -- على رقم نفس الفاتورة. تحديث الـsnapshot هنا جزء من حياة البيعة نفسها،
  -- وبيحصل كمان في معاملة تانية (لما دفعة الرصيد تدخل بعد التأكيد بثانية).
  --
  -- كان الإعداد app.sale_created_here بيتحفظ ويترجّع حوالين التحديث. العلامة
  -- مربوطة برقم الفاتورة ومش محتاجة رجوع: مفيش فاتورة تانية بتتفتح بيها.
  perform public.hesaby_guard_mark('sale_created:' || p_sale_id::text);

  update public.sales
     set previous_balance   = v_fig.previous_balance,
         total_required     = v_fig.total_required,
         paid_at_sale       = v_fig.paid_at_sale,
         new_balance        = v_fig.new_balance,
         balance_snapshot_at = coalesce(balance_snapshot_at, now())
   where id = p_sale_id;
end;
$function$;

commit;
