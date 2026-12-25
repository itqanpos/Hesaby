-- 202612251600_shift_replay_grants.sql
--
-- إغلاق ثغرة: `hesaby.shift_replay` كانت مجرد GUC، وأي عميل `authenticated`
-- يقدر ينفّذ `set_config` ويختم حركة نقدية على وردية **مقفولة** (اتأكد بالتجربة
-- على الحي). التمييز بالدور مستحيل: جوّا أي دالة SECURITY DEFINER،
-- `current_user` بيبقى المالك `postgres`، والـ`role` GUC بيفضل `authenticated`
-- حتى جوّا الدوال الشرعية.
--
-- الحل: إيصال في جدول. دوال المزامنة بس (SECURITY DEFINER) بتقدر تحط إيصال
-- مرتبط برقم الترانزاكشن الحالي، والعميل ما عندوش grant ولا policy على الجدول
-- فمش قادر يحط إيصال ولا يعرف رقم الترانزاكشن قبل ما يبدأ.
--
-- الصلاحيات: RLS مفعّل بصفر policies + revoke all من anon/authenticated/public
-- (حزامين مش واحد).
begin;

create table if not exists public.shift_replay_grants (
  txid       xid8 primary key,
  created_at timestamptz not null default now()
);

alter table public.shift_replay_grants enable row level security;

revoke all on table public.shift_replay_grants from anon, authenticated, public;

comment on table public.shift_replay_grants is
  'إيصالات ترحيل حركات كاش على وردية مقفولة. بتتحط من دوال المزامنة SECURITY DEFINER بس، وبتقبل في الحارس لمدة ساعة.';


-- ---------------------------------------------------------------------------
-- create_offline_sale: إيصال بدل الراية
-- ---------------------------------------------------------------------------
create or replace function public.create_offline_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
returns uuid
language plpgsql
security definer
set search_path to 'public, extensions'
as $fn$
declare
  v_existing uuid;
  v_sale_id uuid;
  v_subtotal numeric(15,4) := 0;
  v_discount numeric(15,4);
  v_tax numeric(15,4);
  v_paid numeric(15,4);
  v_total numeric(15,4);
  v_payment_method text;
  v_item jsonb;
  v_pay jsonb;
  v_leg numeric(15,4);
  v_qty numeric(15,4);
  v_price numeric(15,4);
  v_branch_id uuid;
  v_customer_id uuid;
  v_product_id uuid;
  v_unit_id uuid;
  v_leg_shift uuid;
begin
  -- Membership check.
  if not exists (
    select 1 from public.company_members cm
     where cm.company_id = p_company_id
       and cm.user_id = auth.uid()
       and cm.is_active = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- Idempotency.
  select id into v_existing
  from public.sales
  where company_id = p_company_id
    and client_uuid = p_client_uuid
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- الفرع والعميل لازم يكونوا من نفس الشركة.
  v_branch_id := nullif(p_payload->>'branch_id', '')::uuid;
  if v_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.branches b
     where b.id = v_branch_id and b.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = 'P0001';
  end if;

  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  if v_customer_id is not null and not exists (
    select 1 from public.customers c
     where c.id = v_customer_id and c.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: العميل لا ينتمي للشركة' using errcode = 'P0001';
  end if;

  -- Extract header values.
  v_discount := coalesce((p_payload->>'discount')::numeric, 0);
  v_tax      := coalesce((p_payload->>'tax_amount')::numeric, 0);
  v_paid     := coalesce((p_payload->>'paid_amount')::numeric, 0);
  v_payment_method := nullif(p_payload->>'payment_method', '');

  -- البنود: مش فاضية، كمية > 0، الصنف والوحدة من الشركة، والسعر جوه الحدود.
  if p_payload->'items' is null
     or jsonb_typeof(p_payload->'items') <> 'array'
     or jsonb_array_length(p_payload->'items') = 0 then
    raise exception 'VALIDATION_FAILED: قائمة العناصر فارغة' using errcode = 'P0001';
  end if;

  for v_item in
    select * from jsonb_array_elements(p_payload->'items')
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_unit_id    := nullif(v_item->>'unit_id', '')::uuid;
    v_qty        := nullif(v_item->>'quantity', '')::numeric;
    v_price      := nullif(v_item->>'unit_price', '')::numeric;

    if v_qty is null or v_qty <= 0 then
      raise exception 'VALIDATION_FAILED: الكمية يجب أن تكون أكبر من صفر (product=%)', v_product_id
        using errcode = 'P0001';
    end if;

    if v_unit_id is null then
      raise exception 'VALIDATION_FAILED: unit_id مطلوب في كل بند (product=%)', v_product_id
        using errcode = 'P0001';
    end if;

    if not exists (
      select 1 from public.products p
       where p.id = v_product_id and p.company_id = p_company_id
    ) then
      raise exception 'VALIDATION_FAILED: المنتج % لا ينتمي للشركة', v_product_id
        using errcode = 'P0001';
    end if;

    perform public.assert_sale_item_price(
      p_company_id, v_product_id, v_unit_id, v_price
    );

    v_subtotal := v_subtotal + (v_qty * v_price);
  end loop;

  if v_discount < 0 or v_discount > v_subtotal then
    raise exception 'VALIDATION_FAILED: الخصم % خارج 0..%', v_discount, v_subtotal
      using errcode = 'P0001';
  end if;

  if v_tax < 0 then
    raise exception 'VALIDATION_FAILED: الضريبة لا يمكن أن تكون سالبة' using errcode = 'P0001';
  end if;

  if v_paid < 0 then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع لا يمكن أن يكون سالبًا' using errcode = 'P0001';
  end if;

  v_total := v_subtotal - v_discount + v_tax;

  if v_total < 0 then
    raise exception 'VALIDATION_FAILED: الإجمالي بعد الخصم سالب' using errcode = 'P0001';
  end if;

  -- رسالة مفهومة بدل خرق القيد العام: التطبيق بيعرض رسالة P0001 العربي زي ما هي.
  if v_paid > v_total then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع % أكبر من إجمالي الفاتورة %',
      v_paid, v_total
      using errcode = 'P0001';
  end if;

  -- المسودة بتتكتب بمدفوع صفر: البنود لسه ما اتكتبتش، وكل بند بيقلّل
  -- `subtotal` المؤقت (تريجر recompute_sale_totals)، فمدفوع مقدماً كان
  -- بيخرق sales_paid_amount_not_exceeding_total من أول بند.
  insert into public.sales (
    company_id, branch_id, customer_id, sale_date, status,
    subtotal, discount, tax_amount, total, paid_amount,
    payment_status, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    v_branch_id,
    v_customer_id,
    coalesce((p_payload->>'sale_date')::timestamptz, now()),
    'draft',
    v_subtotal, v_discount, v_tax, v_total, 0,
    'unpaid',
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  -- Insert items — كل بند بمعرّف صنفه ووحدته.
  for v_item in
    select * from jsonb_array_elements(p_payload->'items')
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_unit_id    := nullif(v_item->>'unit_id', '')::uuid;
    v_qty        := coalesce((v_item->>'quantity')::numeric, 0);
    v_price      := coalesce((v_item->>'unit_price')::numeric, 0);

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      v_product_id,
      v_unit_id,
      v_qty, v_price, (v_qty * v_price),
      nullif(v_item->>'notes', '')
    );
  end loop;

  -- Payment legs, still on the draft: the confirmation below records them.
  for v_pay in
    select * from jsonb_array_elements(
      coalesce(p_payload->'payments', '[]'::jsonb)
    )
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    -- الوردية اللي الفلوس دي اتقبضت فيها وقت ما البيعة حصلت. الجهاز بيبعتها
    -- في رجل الدفع وهو أوفلاين؛ من غيرها حارس الحركة النقدية بيختمها بوردية
    -- **وقت المزامنة** (أو يرفض البيعة لو مفيش وردية مفتوحة)، فالفلوس تتحسب
    -- على درج غلط أو البيعة تفضل عالقة في الطابور.
    --
    -- مش بنشترط إن الوردية لسه مفتوحة: البيعة الأوفلاين بتتزامن بعد ساعات
    -- وأحيانًا بعد ما الوردية تقفل، والفلوس مكانها الدرج ده.
    v_leg_shift := null;
    if nullif(v_pay->>'shift_id', '') is not null then
      select s.id
        into v_leg_shift
        from public.shifts s
       where s.id = (v_pay->>'shift_id')::uuid
         and s.company_id = p_company_id
         and s.user_id = auth.uid();

      if v_leg_shift is not null then
        delete from public.shift_replay_grants where created_at < now() - interval '1 hour';
      insert into public.shift_replay_grants (txid)
        values (pg_current_xact_id()) on conflict do nothing;
      end if;
    end if;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by, shift_id
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      coalesce(nullif(v_pay->>'payment_method', ''), 'cash'),
      auth.uid(),
      v_leg_shift
    );
  end loop;

  if v_paid > 0 and v_payment_method is not null
     and jsonb_array_length(coalesce(p_payload->'payments', '[]'::jsonb)) = 0 then
    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_paid,
      v_payment_method,
      auth.uid()
    );
  end if;

  -- المدفوع بعد ما البنود اتكتبت والإجمالي بقى كامل. تريجر sales بيحسب
  -- payment_status من المدفوع/الإجمالي، فمش محتاجين نكتبها هنا.
  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  -- Confirm — fires stock, cash, and customer-balance triggers.
  update public.sales
  set status = 'confirmed',
      confirmed_at = now()
  where id = v_sale_id;

  return v_sale_id;
end;

$fn$;


-- ---------------------------------------------------------------------------
-- create_offline_expense: إيصال بدل الراية
-- ---------------------------------------------------------------------------
create or replace function public.create_offline_expense(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
returns uuid
language plpgsql
security definer
set search_path to 'public, extensions'
as $fn$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_branch_id uuid;
  v_category_id uuid;
  v_shift_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check -----------------------------------------------
  if not public.has_permission(p_company_id, 'expenses.manage') then
    raise exception 'Permission denied: % lacks expenses.manage',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.expenses
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_branch_id := nullif(p_payload->>'branch_id', '')::uuid;
  if v_branch_id is null then
    raise exception 'branch_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.branches
     where id = v_branch_id
       and company_id = p_company_id
  ) then
    raise exception 'Branch % not found in company %',
      v_branch_id, p_company_id
      using errcode = '23503';
  end if;

  v_category_id := nullif(p_payload->>'category_id', '')::uuid;
  if v_category_id is not null then
    if not exists (
      select 1 from public.cash_categories
       where id = v_category_id
         and company_id = p_company_id
    ) then
      raise exception 'Category % not found in company %',
        v_category_id, p_company_id
        using errcode = '23503';
    end if;
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'payment_method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Shift (offline replay) -----------------------------------------
  -- المصروف ده اتصرف من درج وردية معينة وقت ما حصل، والوردية ممكن تكون
  -- اتقفلت قبل المزامنة. بنقبلها زي ما هي: الفلوس خرجت من الدرج ده فعلًا.
  v_shift_id := null;
  if nullif(p_payload->>'shift_id', '') is not null then
    select s.id
      into v_shift_id
      from public.shifts s
     where s.id = (p_payload->>'shift_id')::uuid
       and s.company_id = p_company_id
       and s.user_id = auth.uid();

    if v_shift_id is not null then
      delete from public.shift_replay_grants where created_at < now() - interval '1 hour';
      insert into public.shift_replay_grants (txid)
        values (pg_current_xact_id()) on conflict do nothing;
    end if;
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.expenses (
    company_id, branch_id, category_id, amount, expense_date,
    payment_method, notes, created_by, client_uuid, shift_id
  )
  values (
    p_company_id,
    v_branch_id,
    v_category_id,
    v_amount,
    coalesce((p_payload->>'expense_date')::timestamptz, now()),
    v_method,
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid,
    v_shift_id
  )
  returning id into v_id;

  return v_id;
end;

$fn$;


-- ---------------------------------------------------------------------------
-- create_offline_customer_payment: إيصال بدل الراية
-- ---------------------------------------------------------------------------
create or replace function public.create_offline_customer_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
returns uuid
language plpgsql
security definer
set search_path to 'public, extensions'
as $fn$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_customer_id uuid;
  v_shift_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check (deny-list aware) ------------------------------
  if not public.has_permission(
    p_company_id,
    'customers.record_payment'
  ) then
    raise exception 'Permission denied: % lacks customers.record_payment',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.customer_payments
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;

  if v_customer_id is null then
    raise exception 'customer_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.customers
     where id = v_customer_id
       and company_id = p_company_id
  ) then
    raise exception 'Customer % not found in company %',
      v_customer_id, p_company_id
      using errcode = '23503';
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Shift (offline replay) -----------------------------------------
  -- التحصيل ده اتقبض في درج وردية معينة وقت ما حصل، والوردية ممكن تكون
  -- اتقفلت قبل المزامنة. بنقبلها زي ما هي: الفلوس دخلت الدرج ده فعلًا.
  v_shift_id := null;
  if nullif(p_payload->>'shift_id', '') is not null then
    select s.id
      into v_shift_id
      from public.shifts s
     where s.id = (p_payload->>'shift_id')::uuid
       and s.company_id = p_company_id
       and s.user_id = auth.uid();

    if v_shift_id is not null then
      delete from public.shift_replay_grants where created_at < now() - interval '1 hour';
      insert into public.shift_replay_grants (txid)
        values (pg_current_xact_id()) on conflict do nothing;
    end if;
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.customer_payments (
    company_id, customer_id, amount, method, reference, notes,
    created_by, client_uuid, shift_id
  )
  values (
    p_company_id,
    v_customer_id,
    v_amount,
    v_method,
    nullif(p_payload->>'reference', ''),
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid,
    v_shift_id
  )
  returning id into v_id;

  return v_id;
end;

$fn$;


-- ---------------------------------------------------------------------------
-- الحارس: يقبل الترحيل بإيصال حي بس، ويرفض الراية المجردة برسالة واضحة
-- ---------------------------------------------------------------------------
create or replace function public.trg_cash_transactions_require_open_shift()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $g$
declare
  v_account_type   text;
  v_actor          uuid;
  v_shift_id       uuid;
  v_shift_day      date;
  v_today          date;
  v_tz             text;
  v_require_close  boolean := false;
  v_cashier_id     uuid;
begin
  -- 1) إصلاح أو import بيوقف الحارس لنفس الـtransaction. الأول خالص، قبل أي فحص.
  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- 2) الدرج بس. حركة بطاقة أو بنك أو إنستاباي مش بتتحسب على وردية أصلاً.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = new.company_id;
  v_tz    := coalesce(v_tz, 'Africa/Cairo');
  v_today := (now() at time zone v_tz)::date;

  -- 3) إعداد الشركة: إلزام إغلاق الوردية. مفيش صف إعدادات = مقفول (الافتراضي).
  select coalesce(cs.require_shift_close, false)
    into v_require_close
    from public.company_settings cs
   where cs.company_id = new.company_id;
  v_require_close := coalesce(v_require_close, false);

  -- 4أ) إعادة تشغيل عملية أوفلاين: الوردية جاية من الجهاز وقت ما العملية
  --     حصلت، وممكن تكون اتقفلت بعد كده (المزامنة بتحصل على النت بعدين).
  --     بنقبلها زي ما هي لو بتاعة نفس الشخص ونفس الشركة — الفلوس دي اتقبضت
  --     أو اتصرفت في الدرج ده فعلًا، والمحاسبة لازم تقول كده. الراية دي
  --     بتتحط من دوال المزامنة بس (SECURITY DEFINER) وبتموت مع الترانزاكشن،
  --     فمفيش عميل يقدر يختم حركة على وردية قديمة بنفسه.
  -- محاولة تزوير: الراية وحدها بقت بلا قيمة. لو حد حطها من غير إيصال،
  -- بنرفض برسالة واضحة بدل ما نعدّيها بصمت أو نرجّع null.
  if new.shift_id is not null
     and coalesce(current_setting('hesaby.shift_replay', true), 'off') = 'on'
     and not exists (
           select 1 from public.shift_replay_grants g
            where g.txid = pg_current_xact_id()
              and g.created_at > now() - interval '1 hour'
         ) then
    raise exception using
      errcode = 'P0001',
      message = 'shift_replay_not_authorized',
      detail  = 'A cash movement asked for offline replay without an issued replay grant.',
      hint    = 'Sync through the offline functions; a session flag alone is not accepted.';
  end if;

  if new.shift_id is not null
     and exists (
           select 1 from public.shift_replay_grants g
            where g.txid = pg_current_xact_id()
              and g.created_at > now() - interval '1 hour'
         ) then
    select s.id
      into v_shift_id
      from public.shifts s
     where s.id = new.shift_id
       and s.company_id = new.company_id
       and s.user_id = v_actor;

    if v_shift_id is not null then
      return new;
    end if;

    if v_require_close then
      raise exception using
        errcode = 'P0001',
        message = 'shift_required',
        detail  = 'A replayed cash movement sent a shift that is not this person''s shift in this company.',
        hint    = 'Open a shift first, then repeat the operation.';
    end if;

    new.shift_id := null;
  end if;

  -- 4) الوردية جاية من العميل: بنفحصها بدل ما نصدّقها.
  if new.shift_id is not null then
    select s.id,
           coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
      into v_shift_id, v_shift_day
      from public.shifts s
     where s.id = new.shift_id
       and s.company_id = new.company_id
       and s.user_id = v_actor
       and s.status = 'open';

    if v_shift_id is null then
      -- وردية مش بتاعته أو مش مفتوحة: في الوضع المشدّد دي غلطة، وفي الوضع
      -- المرن بنتجاهلها ونربط الوردية الصح بنفسنا تحت.
      if v_require_close then
        raise exception using
          errcode = 'P0001',
          message = 'shift_required',
          detail  = 'A cash movement sent a shift that is not this person''s open shift in this company.',
          hint    = 'Open a shift first, then repeat the operation.';
      end if;
      new.shift_id := null;
    elsif v_shift_day is not null and v_shift_day < v_today then
      if v_require_close then
        raise exception using
          errcode = 'P0001',
          message = 'shift_previous_day_open',
          detail  = format('The shift sent belongs to %s, which is before today (%s).', v_shift_day, v_today),
          hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
      end if;
      -- مرن: الحركة بتتربط بنفس الوردية القديمة، والتنبيه في الشاشة بيقفلها.
      return new;
    else
      return new;
    end if;
  end if;

  -- 5) مفيش وردية صالحة في الطلب: نربط وردية صاحب الحركة المفتوحة.
  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is not null then
    if v_shift_day is not null and v_shift_day < v_today and v_require_close then
      raise exception using
        errcode = 'P0001',
        message = 'shift_previous_day_open',
        detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
        hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
    end if;
    new.shift_id := v_shift_id;
    return new;
  end if;

  -- 6) مفيش وردية خالص.
  if v_require_close then
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it has no open shift.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  -- 7) الوضع المرن: بنفتح وردية للكاشير. القفل الاستشاري بيمنع إن عمليتين
  --    متزامنتين (فاتورة وحركة كاش تانية) يفتحوا ورديتين لنفس الشخص؛
  --    والفهرس الفريد `uniq_shifts_open_per_user` هو الحاجز الأخير لو حصل
  --    سباق بره المسار ده.
  perform pg_advisory_xact_lock(
    hashtext('shift_auto_open:' || new.company_id::text || ':' || coalesce(v_actor::text, '?'))
  );

  select s.id
    into v_shift_id
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is not null then
    new.shift_id := v_shift_id;
    return new;
  end if;

  select cm.id into v_cashier_id
    from public.company_members cm
   where cm.company_id = new.company_id
     and cm.user_id = v_actor
     and cm.is_active
   order by (cm.role = 'owner') desc
   limit 1;

  if v_cashier_id is null then
    -- مستخدم مش عضو في الشركة: مينفعش نفتح وردية باسمه. نفس رسالة الأول.
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it is not an active member of this company.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  -- الوردية على مستوى الشركة (branch_id فاضي): نفس الخزنة الرئيسية اللي
  -- شاملة الفروع، ومفيش عمود فرع على cash_accounts أصلاً.
  insert into public.shifts (
    company_id, branch_id, cashier_id, user_id, opening_balance, opening_float,
    business_date, status, notes
  ) values (
    new.company_id, null, v_cashier_id, v_actor, 0, 0,
    v_today, 'open', 'وردية اتفتحت تلقائيًا مع أول حركة كاش'
  )
  returning id into v_shift_id;

  new.shift_id := v_shift_id;
  return new;
end;

$g$;

commit;
