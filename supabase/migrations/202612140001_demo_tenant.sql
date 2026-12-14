-- 202612140001_demo_tenant.sql
--
-- بيجهّز «المحل التجريبي» اللي بيستخدمه لينك الديمو (/demo).
--
-- الدالة hesaby_reset_demo() بتنشئ حساب الديمو (demo@hesaby.app) وشركة
-- تجريبية كاملة: فرع، مخزن، وحدات، تصنيفات، ٢٦ صنف، موردين، عملاء،
-- مشتريات، ٥٤ فاتورة بيع، مرتجعين، مصاريف، ووردية مفتوحة. بتشتغل على
-- قاعدة الإنتاج فعلاً (اتشغلت 2026-12-14)، وبتعيد نفسها من غير مشاكل.
--
-- الشركة التجريبية معزولة تمامًا: RLS بيخلي حساب الديمو يشوف شركته بس.
--
-- حارس guard_demo_account بيمنع تغيير باسورد حساب الديمو من التطبيق،
-- عشان زائر ما يقفلش الديمو على الناس.
-- حسابي — محل تجريبي للديمو
-- ينشئ (أو يعيد إنشاء) حساب الديمو + شركة تجريبية كاملة ببيانات جاهزة.
-- التشغيل: مرة واحدة، وأي مرة تحب تصفّر بيانات الديمو وترجّعها زي الأول.

create or replace function public.hesaby_reset_demo()
returns uuid
language plpgsql
security definer
set search_path to 'public', 'auth', 'extensions'
as $fn$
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
  v_date timestamptz;
  i int; j int; k int; n int; m int; sku int := 0;
begin
  -- الحارس على حساب الديمو بيسمح بتغيير الباسورد من هنا بس
  perform set_config('hesaby.demo_seed', 'on', true);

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

    delete from public.companies where id = v_co;

    alter table public.company_members enable trigger trg_company_members_guard_owner;
    alter table public.sales            enable trigger trg_sales_block_delete;
    alter table public.purchases        enable trigger trg_purchases_block_delete;
    alter table public.sale_returns     enable trigger trg_sale_returns_block_delete;
    alter table public.purchase_items   enable trigger trg_purchase_items_guard_mutation;
    alter table public.sale_items       enable trigger trg_sale_items_guard_mutation;
    alter table public.sale_return_items enable trigger trg_sale_return_items_guard_mutation;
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

  -- ============ 7) مشتريات (بضاعة افتتاحية) ============
  -- الحركات النقدية القديمة مش مربوطة بوردية مفتوحة، فبنوقف حارس الوردية هنا بس.
  perform set_config('hesaby.cash_shift_guard', 'off', true);

  -- رصيد افتتاحي للخزنة، عشان الدرج يبدأ موجب زي أي محل شغال
  insert into public.cash_transactions (
    company_id, branch_id, account_id, direction, amount, source_type, notes, recorded_by
  )
  select v_co, v_branch, a.id, 'in', 90000, 'opening',
         'رصيد افتتاحي للخزنة', v_uid
    from public.cash_accounts a
   where a.company_id = v_co and a.type = 'cash'
   limit 1;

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

  -- ============ 8) مبيعات آخر ٣ أسابيع ============
  for k in 1..54 loop
    -- التواريخ طالعة من الأقدم للأحدث، عشان أرقام الفواتير تطلع متسلسلة
    v_date := now()
              - make_interval(days  => greatest(0, 20 - ((k * 21) / 55)),
                              hours => (k % 4),
                              mins  => ((k * 7) % 60));
    v_cust := case when k % 3 = 0 then v_customers[1 + (k % m)] else null end;

    insert into public.sales (
      company_id, branch_id, customer_id, sale_date, status, created_by
    ) values (v_co, v_branch, v_cust, v_date, 'draft', v_uid)
    returning id into v_s;

    for j in 1..(1 + (k % 3)) loop
      i := 1 + ((k * 7 + j * 11) % n);
      insert into public.sale_items (
        company_id, sale_id, product_id, unit_id, quantity, unit_price, line_total
      )
      select v_co, v_s, p.id, p.default_unit_id,
             1 + ((k + j) % 4), v_prices[i], 0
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

  perform set_config('hesaby.cash_shift_guard', 'on', true);

  -- صنفين قربوا يخلصوا، عشان شاشة «قارب على النفاد» تبقى ليها معنى
  update public.products p
     set min_stock = ib.quantity_on_hand + 4
    from public.inventory_balances ib
   where ib.product_id = p.id
     and ib.company_id = v_co
     and p.name in ('جبنة رومي (كيلو)', 'نسكافيه ١٠٠ جم');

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
$fn$;

-- حارس حساب الديمو: زائر مش المفروض يغيّر باسورد الحساب المشترك ويقفل
-- الديمو على كل الناس. تغيير الباسورد من ملف التجهيز بس هو المسموح.
create or replace function public.guard_demo_account()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $g$
begin
  if old.email = 'demo@hesaby.app'
     and new.encrypted_password is distinct from old.encrypted_password
     and coalesce(current_setting('hesaby.demo_seed', true), 'off') <> 'on'
  then
    raise exception 'حساب الديمو مشترك، ومينفعش تغيير كلمة مروره من التطبيق';
  end if;
  return new;
end;
$g$;

drop trigger if exists trg_guard_demo_account on auth.users;
create trigger trg_guard_demo_account
  before update on auth.users
  for each row execute function public.guard_demo_account();

revoke all on function public.hesaby_reset_demo() from public;
revoke all on function public.hesaby_reset_demo() from anon;
revoke all on function public.hesaby_reset_demo() from authenticated;

select public.hesaby_reset_demo() as demo_company_id;
