-- Cash / treasury functions aligned with the live production definitions.
-- Source: pg_get_functiondef() snapshot of the live database, 2026-12-20.
--
-- WHY THIS FILE EXISTS
--   Two gaps against production, both money related:
--
--   A. These functions exist in production and in no migration at all:
--      ensure_cash_accounts, ensure_main_treasury, cash_transactions_default_treasury,
--      zz_ensure_cash_accounts_on_company, notify_open_shift_reminders,
--      update_purchase_paid_amount, and the create_sale_draft overload that takes
--      p_client_uuid. The first three are what create a company's default treasury
--      accounts - without them cash posting fails, or silently does nothing, on a
--      database built from the migrations.
--
--   B. These exist in both but the repository version predates production:
--      cash_record_sale_payment        (rep-custody routing, loud failure)
--      trg_cash_from_supplier_payment  (loud failure, Arabic hint)
--      trg_cash_transactions_require_open_shift (company timezone, require_shift_close)
--      sales_uncollected_total         (credit-note returns subtracted)
--      write_sale_balance_snapshot     (delegates to recompute_sale_balance_snapshot)
--      close_shift_with_count          (shift ownership / role check)
--      create_offline_sale             (body only; signature already matches)
--
-- WHAT IT DOES
--   create or replace only. Bodies copied verbatim from production. No drops, no
--   table changes, no logic changes, no reformatting.
--
-- NOT INCLUDED
--   The company_backup_* / backup stage family. Those functions need the tables
--   backup_registry, backup_restore_jobs and backup_stage_rows, which no migration
--   creates, and they reference backup_company_tables, which does not exist even in
--   production. Restoring them alone would only restore functions that cannot run.
--
-- NOTE
--   Already applied in production. This file exists so that a fresh or staging
--   environment matches production.

-- ===== cash_transactions_default_treasury() =====
CREATE OR REPLACE FUNCTION public.cash_transactions_default_treasury()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.treasury_id is not null then
    return new;
  end if;

  select t.id
    into new.treasury_id
    from public.treasuries t
   where t.company_id = new.company_id
     and t.kind = 'main'
     and t.is_active
     and t.branch_id is null
   order by t.created_at, t.id
   limit 1;

  if new.treasury_id is null and new.branch_id is not null then
    select t.id
      into new.treasury_id
      from public.treasuries t
     where t.company_id = new.company_id
       and t.kind = 'main'
       and t.is_active
       and t.branch_id = new.branch_id
     order by t.created_at, t.id
     limit 1;
  end if;

  if new.treasury_id is null then
    select t.id
      into new.treasury_id
      from public.treasuries t
     where t.company_id = new.company_id
       and t.kind = 'main'
       and t.is_active
     order by t.created_at, t.id
     limit 1;
  end if;

  return new;
end;
$function$;

-- ===== ensure_cash_accounts(p_company_id uuid) =====
CREATE OR REPLACE FUNCTION public.ensure_cash_accounts(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_types text[] := array['cash', 'card', 'bank'];
  v_labels text[] := array['الخزنة النقدية', 'حساب البطاقة', 'حساب البنك'];
  v_type text;
  v_label text;
  v_account_id uuid;
  v_created int := 0;
  v_gl_code text;
  v_gl_account_id uuid;
begin
  for i in 1 .. array_length(v_types, 1) loop
    v_type := v_types[i];
    v_label := v_labels[i];

    select id into v_account_id
      from public.cash_accounts
     where company_id = p_company_id
       and type = v_type
       and is_active = true
     order by created_at
     limit 1;

    if v_account_id is not null then
      continue;
    end if;

    insert into public.cash_accounts (company_id, name, type, is_active)
    values (p_company_id, v_label, v_type, true)
    returning id into v_account_id;

    v_created := v_created + 1;

    v_gl_code := public.gl_code_for_cash_type(v_type);
    select id into v_gl_account_id
      from public.gl_accounts
     where company_id = p_company_id
       and code = v_gl_code
     limit 1;

    if v_gl_account_id is not null then
      update public.gl_accounts
         set cash_account_id = v_account_id
       where id = v_gl_account_id
         and cash_account_id is null;
    end if;
  end loop;

  return v_created;
end;
$function$;

-- ===== ensure_main_treasury(p_company_id uuid) =====
CREATE OR REPLACE FUNCTION public.ensure_main_treasury(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_account uuid;
begin
  select id into v_id
    from public.treasuries
   where company_id = p_company_id
     and kind = 'main'
   order by created_at
   limit 1;

  if v_id is not null then
    return v_id;
  end if;

  perform public.ensure_cash_accounts(p_company_id);

  select id into v_account
    from public.cash_accounts
   where company_id = p_company_id
     and type = 'cash'
     and is_active = true
   order by created_at
   limit 1;

  if v_account is null then
    return null;
  end if;

  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id, is_active)
  values (p_company_id, null, 'الخزنة الرئيسية', 'main', v_account, true)
  returning id into v_id;

  return v_id;
end;
$function$;

-- ===== zz_ensure_cash_accounts_on_company() =====
CREATE OR REPLACE FUNCTION public.zz_ensure_cash_accounts_on_company()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.ensure_cash_accounts(new.id);
  perform public.ensure_main_treasury(new.id);
  return null;
end;
$function$;

-- ===== cash_record_sale_payment(p_company_id uuid, p_sale_id uuid, p_sale_payment_id uuid, p_amount numeric, p_method text, p_created_by uuid) =====
CREATE OR REPLACE FUNCTION public.cash_record_sale_payment(p_company_id uuid, p_sale_id uuid, p_sale_payment_id uuid, p_amount numeric, p_method text, p_created_by uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type          text;
  v_account_id    uuid;
  v_category_id   uuid;
  v_category_name text;
  v_rep_treasury  uuid;
  v_rep_account   uuid;
begin
  -- Already recorded for this leg: nothing to do.
  if exists (
    select 1 from public.cash_transactions
     where sale_payment_id = p_sale_payment_id
  ) then
    return;
  end if;

  v_type := public.cash_method_to_account_type(p_method);

  -- الحساب بنوع طريقة الدفع بالظبط. مفيش رجوع للكاش: دفع بطاقة على درج
  -- الكاش بيخلي الدرج المتوقع أكبر من اللي فيه فعلاً.
  v_account_id := public.cash_ensure_account(p_company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = 'cash_account_missing',
      detail  = format('No active cash account for company %s.', p_company_id),
      hint    = 'اعمل حساب كاش للشركة من الخزنة قبل تسجيل بيع نقدي.';
  end if;

  -- كاش بيع المندوب بيروح خزنة عهدته، مش خزنة الفرع.
  --
  -- الـtrigger `trg_cash_transactions_fill_treasury` بيحترم `treasury_id` لو
  -- موجود (بيبدأ بـ`if new.treasury_id is null`)، فمش محتاج تعديل. المشكلة
  -- كانت إن الدالة دي عمرها ما حطت `treasury_id`، فالـtrigger كان بيختار
  -- خزنة الفرع الرئيسية.
  --
  -- بيع المندوب النقدي هو نفسه نقدية خزنة عهدته: الوردية بتفتح على رصيد
  -- العهدة، فلو الحركة اتسجلت على خزنة الفرع، إغلاق الوردية ما يتطابقش أبدًا.
  -- البطاقة بتفضل على حساب البطاقة (العهدة نقدية).
  if v_type = 'cash' then
    select t.id, t.cash_account_id
      into v_rep_treasury, v_rep_account
      from public.sales s
      join public.sales_reps sr on sr.id = s.sales_rep_id
      join public.treasuries t  on t.id = sr.treasury_id
     where s.id = p_sale_id
       and s.company_id = p_company_id
       and t.kind = 'rep_custody'
       and t.is_active
     limit 1;

    if v_rep_treasury is not null and v_rep_account is not null then
      v_account_id := v_rep_account;
    end if;
  end if;

  v_category_name := case
    when v_type = 'cash' then 'بيع نقدي'
    else 'بيع بطاقة'
  end;
  v_category_id := public.cash_category_id(p_company_id, v_category_name);

  insert into public.cash_transactions (
    company_id,
    account_id,
    category_id,
    direction,
    amount,
    source_type,
    source_id,
    reference,
    recorded_by,
    sale_payment_id,
    treasury_id
  ) values (
    p_company_id,
    v_account_id,
    v_category_id,
    'in',
    p_amount,
    'sale',
    p_sale_id,
    'دفعة من بيع',
    coalesce(p_created_by, auth.uid()),
    p_sale_payment_id,
    v_rep_treasury
  );
end;
$function$;

-- ===== close_shift_with_count(p_shift_id uuid, p_counted_cash numeric, p_notes text) =====
CREATE OR REPLACE FUNCTION public.close_shift_with_count(p_shift_id uuid, p_counted_cash numeric, p_notes text DEFAULT NULL::text)
 RETURNS shifts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_shift       public.shifts;
  v_movement    numeric;
  v_expected    numeric;
  v_has_opening boolean;
  v_actor       uuid := auth.uid();
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  -- الملكية: العضو النشط في نفس الشركة، وبعدها إما صاحب الوردية أو دور
  -- إداري. الرد واحد في الحالتين عشان ما نسرّبش وجود وردية لغير أعضاء الشركة.
  if v_actor is not null then
    if not public.is_company_member(v_shift.company_id) then
      raise exception using errcode = 'P0001', message = 'shift_not_found';
    end if;

    if v_shift.user_id is distinct from v_actor
       and not public.has_company_role(
             v_shift.company_id,
             array['owner', 'admin', 'manager']
           ) then
      raise exception using
        errcode = '42501',
        message = 'shift_not_yours',
        detail  = 'Only the person whose shift this is, or an owner/admin/manager of the company, can close it.',
        hint    = 'Ask a manager to close the shift.';
    end if;
  end if;

  if v_shift.status <> 'open' then
    raise exception using errcode = 'P0001', message = 'shift_already_closed';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception using errcode = 'P0001', message = 'counted_cash_required';
  end if;

  -- اللي بيتعد في الدرج هو حركات حسابات الكاش. بطاقة أو بنك أو إنستاباي
  -- مش موجودين في الدرج، فمش بيدخلوا في المتوقع.
  select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
    into v_movement
    from public.cash_transactions ct
    join public.cash_accounts ca on ca.id = ct.account_id
   where ct.shift_id = p_shift_id
     and ca.type     = 'cash';

  -- الوردية اللي ليها حركة افتتاحي: الافتتاحي داخل في الحركات خلاص.
  -- الوردية اللي ملهاش (قديمة، أو مفتوحة قبل ما التريجر يتنفذ): الأساس القديم.
  select exists (
    select 1 from public.cash_transactions ct
     where ct.shift_id = p_shift_id
       and ct.source_type = 'shift_opening'
  ) into v_has_opening;

  if v_has_opening then
    v_expected := v_movement;
  else
    v_expected := coalesce(v_shift.opening_float, v_shift.opening_balance, 0) + v_movement;
  end if;

  update public.shifts
     set status                  = 'closed',
         closed_at               = now(),
         opening_float           = coalesce(v_shift.opening_float, v_shift.opening_balance, 0),
         counted_cash            = p_counted_cash,
         expected_closing_balance = v_expected,
         actual_closing_balance  = p_counted_cash,
         variance                = p_counted_cash - v_expected,
         notes                   = coalesce(p_notes, v_shift.notes)
   where id = p_shift_id
  returning * into v_shift;

  return v_shift;
end;
$function$;

-- ===== create_offline_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb) =====
CREATE OR REPLACE FUNCTION public.create_offline_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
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

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      coalesce(nullif(v_pay->>'payment_method', ''), 'cash'),
      auth.uid()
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
$function$;

-- ===== create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb, p_client_uuid uuid) =====
CREATE OR REPLACE FUNCTION public.create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb, p_client_uuid uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_sale_id uuid;
  v_item    jsonb;
  v_pay     jsonb;
  v_qty     numeric(15,4);
  v_price   numeric(15,4);
  v_leg     numeric(15,4);
  v_sum     numeric(15,4) := 0;
  v_paid    numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  -- Idempotency: the same save retried (network drop, double tap) must not
  -- write a second invoice. `client_uuid` comes from the caller and is unique
  -- per save attempt.
  if p_client_uuid is not null then
    select s.id into v_sale_id
      from public.sales s
     where s.company_id = p_company_id
       and s.client_uuid = p_client_uuid
     limit 1;

    if v_sale_id is not null then
      return v_sale_id;
    end if;
  end if;

  insert into public.sales (
    company_id, branch_id, customer_id, sale_date,
    discount, tax_amount, paid_amount,
    invoice_number, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    p_branch_id,
    p_customer_id,
    coalesce(p_sale_date, now()),
    coalesce(p_discount, 0),
    coalesce(p_tax_amount, 0),
    0,
    nullif(btrim(coalesce(p_invoice_number, '')), ''),
    nullif(btrim(coalesce(p_notes, '')), ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    -- حدود السعر للصنف (بند 7 من مراجعة الأمان): نفس قاعدة شاشة البيع،
    -- وبتتنفّذ في نفس مكان `create_sale_draft` القديمة — قبل كتابة البند.
    perform public.assert_sale_item_price(
      p_company_id,
      (v_item->>'product_id')::uuid,
      nullif(v_item->>'unit_id', '')::uuid,
      v_price
    );

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- Payment legs, in the same transaction as the invoice they belong to.
  -- The cash movement waits for the confirmation (section 4).
  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    -- sale_payments rejects amount <= 0; a zero leg means "nothing paid".
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid(),
      -- The shift the client says the money belongs to. The guard on
      -- cash_transactions checks it before it is used.
      nullif(btrim(coalesce(v_pay->>'shift_id', '')), '')::uuid
    );

    v_sum := v_sum + v_leg;
  end loop;

  -- With legs, the money that moved is their sum. Without legs, the caller's
  -- paid amount is all there is (paid_amount <= total needs the item total
  -- first, so this update comes last).
  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  -- منع البيع الآجل (إعداد الشركة allow_credit_sale): الباقي على العميل
  -- ممنوع لما الإعداد مقفول. الفحص هنا — بعد إدخال البنود وضبط الخصم
  -- والضريبة، لأن الإجمالي بيتحسب منهم — وقبل أي كتابة على paid_amount.
  -- الفحص في السيرفر مش في الواجهة، فأي عميل قديم أو نداء مباشر بيخضع له.
  if coalesce(v_paid, 0) < coalesce((select s.total from public.sales s where s.id = v_sale_id), 0)
     and not coalesce((select cs.allow_credit_sale
                         from public.company_settings cs
                        where cs.company_id = p_company_id), true)
  then
    raise exception 'البيع الآجل مقفول في إعدادات الشركة'
      using errcode = '42501';
  end if;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  return v_sale_id;
end;
$function$;

-- ===== notify_open_shift_reminders(p_force boolean) =====
CREATE OR REPLACE FUNCTION public.notify_open_shift_reminders(p_force boolean DEFAULT false)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_now_cairo timestamp := (now() at time zone 'Africa/Cairo');
  v_today     date      := v_now_cairo::date;
  v_hour      integer   := extract(hour from v_now_cairo)::integer;
  v_sent      integer   := 0;
  v_route     text      := 'shifts';
  r           record;
begin
  -- الباب الزمني: ٢١:٠٠ بتوقيت القاهرة. الكرون كل ساعة، والقرار هنا.
  if not p_force and v_hour <> 21 then
    return 0;
  end if;

  -- ١) صاحب الوردية: إشعار واحد بعدد وردياته المفتوحة.
  for r in
    select s.company_id,
           s.user_id,
           count(*) as open_shifts
      from public.shifts s
      join public.company_members cm
        on cm.company_id = s.company_id
       and cm.user_id    = s.user_id
       and cm.is_active
     where s.status  = 'open'
       and s.user_id is not null
     group by s.company_id, s.user_id
  loop
    if public.notify_user(
         p_company_id => r.company_id,
         p_user_id    => r.user_id,
         p_type       => 'shift_open_reminder',
         p_severity   => 'warning',
         p_title      => 'وردية لسه مفتوحة',
         p_body       => case
                           when r.open_shifts = 1 then
                             'ورديتك لسه مفتوحة. اقفلها بالمعدود والفرق قبل آخر اليوم — أول حركة كاش بكرة هتتوقف لحد ما تتقفل.'
                           else
                             format('عندك %s ورديات مفتوحة. اقفلهم بالمعدود والفرق قبل آخر اليوم — أول حركة كاش بكرة هتتوقف لحد ما يتقفلوا.', r.open_shifts)
                         end,
         p_route      => v_route,
         p_dedupe_key => 'shift_open_reminder:' || r.user_id::text || ':' || v_today::text
       ) is not null then
      v_sent := v_sent + 1;
    end if;
  end loop;

  -- ٢) owner/admin: نسخة واحدة للشركة. نفس الـdedupe_key لو الشخص نفسه صاحب
  -- وردية، فالـinsert بيتخطى (on conflict do nothing) ومايتكررش عليه.
  for r in
    select cm.company_id,
           cm.user_id,
           count(distinct s.id) as open_shifts
      from public.company_members cm
      join public.shifts s
        on s.company_id = cm.company_id
       and s.status     = 'open'
     where cm.is_active
       and cm.role in ('owner', 'admin')
       and cm.user_id is not null
     group by cm.company_id, cm.user_id
  loop
    if public.notify_user(
         p_company_id => r.company_id,
         p_user_id    => r.user_id,
         p_type       => 'shift_open_reminder',
         p_severity   => 'warning',
         p_title      => 'ورديات لسه مفتوحة',
         p_body       => case
                           when r.open_shifts = 1 then
                             'فيه وردية مفتوحة على الشركة. اقفلها بالمعدود والفرق قبل آخر اليوم — أول حركة كاش بكرة هتتوقف لحد ما تتقفل.'
                           else
                             format('فيه %s ورديات مفتوحة على الشركة. اقفلهم بالمعدود والفرق قبل آخر اليوم — أول حركة كاش بكرة هتتوقف لحد ما يتقفلوا.', r.open_shifts)
                         end,
         p_route      => v_route,
         p_dedupe_key => 'shift_open_reminder:' || r.user_id::text || ':' || v_today::text
       ) is not null then
      v_sent := v_sent + 1;
    end if;
  end loop;

  return v_sent;
end;
$function$;

-- ===== sales_uncollected_total(p_company_id uuid, p_branch_id uuid, p_status text, p_payment_status text, p_from timestamp with time zone, p_to timestamp with time zone, p_customer_id uuid, p_customer_ids uuid[], p_invoice_search text) =====
CREATE OR REPLACE FUNCTION public.sales_uncollected_total(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_status text DEFAULT NULL::text, p_payment_status text DEFAULT NULL::text, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_customer_id uuid DEFAULT NULL::uuid, p_customer_ids uuid[] DEFAULT NULL::uuid[], p_invoice_search text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with scope as (
    select s.total, s.paid_amount, s.customer_id
      from public.sales s
     where s.company_id = p_company_id
       and s.status = coalesce(p_status, 'confirmed')
       and (p_branch_id is null or s.branch_id = p_branch_id)
       and (p_payment_status is null or s.payment_status = p_payment_status)
       and (p_from is null or s.sale_date >= p_from)
       and (p_to is null or s.sale_date <= p_to)
       and (p_customer_id is null or s.customer_id = p_customer_id)
       and (
             nullif(trim(coalesce(p_invoice_search, '')), '') is null
             or s.invoice_number ilike '%' || trim(p_invoice_search) || '%'
             or (p_customer_ids is not null and s.customer_id = any(p_customer_ids))
           )
  ),
  dues as (
    select coalesce(sum(greatest(total - paid_amount, 0)), 0)::numeric as gross,
           count(*) filter (where total - paid_amount > 0)::bigint as invoices_with_due
      from scope
  ),
  credits as (
    -- نفس شرط «الخصم شغال» مكرر هنا وفي jsonb تحت: الـCTE مفيهاش أعمدة
    -- محجوزة ولا اسم زي on، عشان ما نقعش في كلمة محجوزة تاني.
    select coalesce(sum(r.total), 0)::numeric as amount
      from public.sale_returns r
     where p_payment_status is null
       and nullif(btrim(coalesce(p_invoice_search, '')), '') is null
       and (p_status is null or p_status = 'confirmed')
       and r.company_id = p_company_id
       and r.status = 'confirmed'
       and r.refund_method = 'credit_note'
       and r.total > 0
       and (p_branch_id is null or r.branch_id = p_branch_id)
       and (p_from is null or r.return_date >= (p_from at time zone 'UTC')::date)
       and (p_to is null or r.return_date <= (p_to at time zone 'UTC')::date)
       and (p_customer_id is null or r.customer_id = p_customer_id)
       and (p_customer_ids is null or r.customer_id = any(p_customer_ids))
  )
  select jsonb_build_object(
           'uncollected_total', greatest(d.gross - c.amount, 0),
           'uncollected_gross', d.gross,
           'credit_notes_total', c.amount,
           'credit_notes_applied', (
             p_payment_status is null
             and nullif(btrim(coalesce(p_invoice_search, '')), '') is null
             and (p_status is null or p_status = 'confirmed')
           ),
           'invoices_with_due', d.invoices_with_due
         )
    from dues d
    cross join credits c;
$function$;

-- ===== trg_cash_from_supplier_payment() =====
CREATE OR REPLACE FUNCTION public.trg_cash_from_supplier_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type        text;
  v_account_id  uuid;
  v_category_id uuid;
begin
  v_type := public.cash_method_to_account_type(coalesce(new.payment_method, 'cash'));

  v_account_id := public.cash_default_account_id(new.company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = v_type || '_account_missing',
      detail  = format(
        'الدفعة بطريقة %s محتاجة حساب خزنة من نوع %s، والشركة %s ماعندهاش حساب بالشكل ده.',
        coalesce(new.payment_method, 'cash'), v_type, new.company_id
      ),
      hint    = 'شغّل ensure_cash_accounts للشركة، أو أضف حساب خزنة من النوع ده من شاشة الخزنة.';
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'دفعة مورد');

  insert into public.cash_transactions (
    company_id,
    account_id,
    category_id,
    direction,
    amount,
    source_type,
    source_id,
    reference,
    recorded_by
  ) values (
    new.company_id,
    v_account_id,
    v_category_id,
    'out',
    new.amount,
    'supplier_payment',
    new.id,
    coalesce(new.reference, 'دفعة مورد'),
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$;

-- ===== trg_cash_transactions_require_open_shift() =====
CREATE OR REPLACE FUNCTION public.trg_cash_transactions_require_open_shift()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$;

-- ===== write_sale_balance_snapshot() =====
CREATE OR REPLACE FUNCTION public.write_sale_balance_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.status <> 'confirmed'
     or new.customer_id is null
     or new.balance_snapshot_at is not null then
    return new;
  end if;

  begin
    perform public.recompute_sale_balance_snapshot(new.id);
  exception
    when others then
      -- الفشل مش بيمنع البيع، بس مفيش صمت: التحذير بيتسجل في لوج Postgres
      -- برقم الفاتورة وكود الخطأ ونصه.
      raise warning
        'write_sale_balance_snapshot: snapshot فشل للفاتورة % (SQLSTATE %): %',
        new.id, sqlstate, sqlerrm;
  end;

  return new;
end;
$function$;

-- ===== update_purchase_paid_amount(p_purchase_id uuid, p_new_amount numeric) =====
CREATE OR REPLACE FUNCTION public.update_purchase_paid_amount(p_purchase_id uuid, p_new_amount numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company      uuid;
  v_old_amount   numeric;
  v_old_payment  uuid;
  v_new_payment  uuid;
  v_shift_id     uuid;
  v_shift_status text;
  v_movement_id  uuid;
begin
  if p_new_amount is null or p_new_amount < 0 then
    raise exception using
      errcode = 'check_violation',
      message = 'invalid_paid_amount',
      detail  = 'paid amount must be zero or more';
  end if;

  select p.company_id, p.paid_amount
    into v_company, v_old_amount
    from public.purchases p
   where p.id = p_purchase_id
   for update;

  if v_company is null then
    raise exception using
      errcode = 'no_data_found',
      message = 'purchase_not_found';
  end if;

  if not public.has_company_role(v_company, array['owner', 'admin']) then
    raise exception using
      errcode = '42501',
      message = 'not allowed to change a purchase paid amount';
  end if;

  -- دفعة الإنشاء (لو موجودة).
  select sp.id
    into v_old_payment
    from public.supplier_payments sp
   where sp.purchase_id = p_purchase_id
     and sp.notes = 'دفعة عند الإنشاء'
   order by sp.created_at
   limit 1;

  if v_old_payment is not null then
    -- وردية مقفولة → مفيش تعديل. نفس سياسة كل حركة كاش.
    for v_movement_id, v_shift_id in
      select ct.id, ct.shift_id
        from public.cash_transactions ct
       where ct.source_type = 'supplier_payment'
         and ct.source_id = v_old_payment
    loop
      if v_shift_id is not null then
        select s.status into v_shift_status
          from public.shifts s
         where s.id = v_shift_id;

        if coalesce(v_shift_status, 'closed') = 'closed' then
          raise exception using
            errcode = 'check_violation',
            message = 'shift_closed_amount_locked',
            detail  = 'The initial payment sits on a closed shift.',
            hint    = 'اعكس الدفعة وسجّل واحدة جديدة بدل تعديل المبلغ.';
        end if;
      end if;
    end loop;

    -- الحركة الأول: بعد مسحها الدفعة بقت من غير كاش، فحارس الحذف بيعديها.
    delete from public.cash_transactions
     where source_type = 'supplier_payment'
       and source_id = v_old_payment;

    delete from public.supplier_payments where id = v_old_payment;
  end if;

  if p_new_amount > 0 then
    insert into public.supplier_payments (
      company_id, supplier_id, purchase_id, amount, payment_method,
      payment_date, notes, created_by
    )
    select p.company_id, p.supplier_id, p.id, p_new_amount,
           coalesce(p.payment_method, 'cash'),
           coalesce(p.purchase_date, current_date),
           'دفعة عند الإنشاء',
           auth.uid()
      from public.purchases p
     where p.id = p_purchase_id
    returning id into v_new_payment;
  end if;

  update public.purchases
     set paid_amount = p_new_amount
   where id = p_purchase_id;

  return jsonb_build_object(
    'purchase_id',  p_purchase_id,
    'old_amount',   coalesce(v_old_amount, 0),
    'new_amount',   p_new_amount,
    'payment_id',   v_new_payment
  );
end;
$function$;
