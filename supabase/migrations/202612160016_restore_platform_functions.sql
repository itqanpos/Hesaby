-- ============================================================================
-- 202612160016_restore_platform_functions.sql
--
-- بند (10) — تصدير دوال `public` الموجودة على الإنتاج ومش في `supabase/migrations`.
-- المجموعة: المنصة والشركات والباقات والدفع والمتنوع
-- عدد الدوال: 49
--
-- المصدر: تفريغ `pg_get_functiondef` الحي (16 ديسمبر 2026) — منقول بايت ببايت.
-- الترتيب داخل الملف: الدوال اللي بتتنادى من دالة تانية بتتأخر عن اللي بتناديها
-- (مهم لدوال `LANGUAGE sql` لأن Postgres بيتحقق من جسمها وقت الإنشاء).
--
-- الصلاحيات: مسحوبة من public و anon، وممنوحة لـauthenticated و service_role.
-- أي دالة محتاجة anon لازم تتسجّل في whitelist 075 صراحةً.
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;

-- add_payment_atomic(jsonb)
CREATE OR REPLACE FUNCTION public.add_payment_atomic(p_payment jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_id UUID;
    v_idem TEXT;
    v_existing UUID;
    v_party_id UUID;
    v_amount NUMERIC;
    v_type TEXT;
    v_old_bal NUMERIC;
    v_new_bal NUMERIC;
    v_delta NUMERIC;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    v_id       := COALESCE((p_payment->>'id')::uuid, gen_random_uuid());
    v_idem     := NULLIF(p_payment->>'idempotency_key', '');
    v_party_id := NULLIF(p_payment->>'party_id', '')::uuid;
    v_amount   := ABS(COALESCE((p_payment->>'amount')::numeric, 0));
    v_type     := p_payment->>'type';

    IF v_amount <= 0 THEN
        RAISE EXCEPTION 'amount must be > 0' USING errcode='P0006';
    END IF;
    IF v_type NOT IN ('payment_in','payment_out') THEN
        RAISE EXCEPTION 'invalid payment type' USING errcode='P0004';
    END IF;
    IF v_party_id IS NULL THEN
        RAISE EXCEPTION 'party_id required' USING errcode='P0004';
    END IF;

    IF v_idem IS NOT NULL THEN
        SELECT id INTO v_existing FROM transactions
         WHERE tenant_id = v_tenant AND idempotency_key = v_idem LIMIT 1;
        IF FOUND THEN
            RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
        END IF;
    END IF;
    SELECT id INTO v_existing FROM transactions WHERE id = v_id;
    IF FOUND THEN
        RETURN jsonb_build_object('success', true, 'id', v_id, 'deduplicated', true);
    END IF;

    INSERT INTO transactions (
        id, tenant_id, type, amount, party_id, payment_method,
        reference, notes, date, created_by,
        device_id, idempotency_key
    ) VALUES (
        v_id, v_tenant, v_type, v_amount, v_party_id,
        COALESCE(p_payment->>'payment_method', 'cash'),
        p_payment->>'reference',
        p_payment->>'notes',
        COALESCE((p_payment->>'date')::date, CURRENT_DATE),
        auth.uid(),
        p_payment->>'device_id',
        v_idem
    );

    SELECT balance INTO v_old_bal FROM parties
     WHERE id = v_party_id AND tenant_id = v_tenant FOR UPDATE;

    IF FOUND THEN
        v_delta := CASE WHEN v_type = 'payment_in' THEN v_amount ELSE -v_amount END;
        v_new_bal := COALESCE(v_old_bal, 0) + v_delta;
        UPDATE parties
           SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
         WHERE id = v_party_id;
    ELSE
        RAISE EXCEPTION 'Party not found: %', v_party_id USING errcode='P0001';
    END IF;

    RETURN jsonb_build_object('success', true, 'id', v_id);
END;
$function$;
revoke all on function public.add_payment_atomic(jsonb) from public, anon;
grant execute on function public.add_payment_atomic(jsonb) to authenticated, service_role;

-- app_plans_catalog()
CREATE OR REPLACE FUNCTION public.app_plans_catalog()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_out jsonb;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  select coalesce(jsonb_agg(x.plan_json order by x.sort_order, x.price), '[]'::jsonb)
    into v_out
    from (
      select p.sort_order,
             p.price,
             jsonb_build_object(
               'code',               p.code,
               'plan_row_id',        p.id,
               'package_key',        p.package_key,
               'name',               p.name,
               'label',              p.label,
               'billing_cycle',      p.billing_cycle,
               'price',              p.price,
               'currency',           'EGP',
               'vat_included',       p.vat_included,
               'trial_days',         p.trial_days,
               'price_lock_months',  p.price_lock_months,
               'limits_soft',        p.limits_soft,
               'price_note',         p.price_note,
               'tier',               p.tier,
               'duration_days',      p.duration_days,
               'max_users',          p.max_users,
               'max_branches',       p.max_branches,
               'max_reps',           p.max_reps,
               'max_devices',        p.max_devices,
               'max_products',       p.max_products,
               'max_invoices_month', p.max_invoices_month,
               'storage_mb',         p.storage_mb,
               'features',           p.features
             ) as plan_json
        from public.subscription_plans p
       where p.is_active
    ) x;
  return v_out;
end;
$function$;
revoke all on function public.app_plans_catalog() from public, anon;
grant execute on function public.app_plans_catalog() to authenticated, service_role;

-- assign_sale_invoice_number()
CREATE OR REPLACE FUNCTION public.assign_sale_invoice_number()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if new.invoice_number is null and new.status = 'confirmed' then
    new.invoice_number := public.next_sale_invoice_number(new.company_id);
  end if;
  return new;
end;
$function$;
revoke all on function public.assign_sale_invoice_number() from public, anon;
grant execute on function public.assign_sale_invoice_number() to authenticated, service_role;

-- company_limit_status(uuid)
CREATE OR REPLACE FUNCTION public.company_limit_status(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company public.companies;
  v_usage   jsonb;
  v_exceeded text[] := '{}';
  v_assigned jsonb;
begin
  select * into v_company from public.companies where id = p_company_id;
  if v_company.id is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  v_usage := public.company_usage(p_company_id);

  -- آخر إسناد باقة مسجّل (للاسم والمعرّف فقط، لا للحدود)
  select jsonb_build_object(
           'plan_row_id', a.metadata->>'plan_row_id',
           'plan_name', a.metadata->>'plan_name',
           'plan_label', a.metadata->>'plan_label',
           'assigned_at', a.created_at)
    into v_assigned
    from public.audit_logs a
   where a.entity_type = 'company'
     and a.entity_id = p_company_id
     and a.action = 'company.plan_assigned'
   order by a.created_at desc
   limit 1;

  if v_company.max_users is not null and (v_usage->>'users')::int > v_company.max_users then
    v_exceeded := array_append(v_exceeded, 'users');
  end if;
  if v_company.max_products is not null and (v_usage->>'products')::int > v_company.max_products then
    v_exceeded := array_append(v_exceeded, 'products');
  end if;
  if v_company.max_invoices_month is not null and (v_usage->>'invoices_month')::int > v_company.max_invoices_month then
    v_exceeded := array_append(v_exceeded, 'invoices_month');
  end if;
  if v_company.max_branches is not null and (v_usage->>'branches')::int > v_company.max_branches then
    v_exceeded := array_append(v_exceeded, 'branches');
  end if;
  if v_company.max_reps is not null and (v_usage->>'reps')::int > v_company.max_reps then
    v_exceeded := array_append(v_exceeded, 'reps');
  end if;

  return jsonb_build_object(
    'company_id', p_company_id,
    'company_name', v_company.name,
    'plan_id', v_company.plan_id,
    'plan_tier', v_company.plan_id,
    'assigned_plan', v_assigned,
    'usage', v_usage,
    'limits', jsonb_build_object(
      'users', v_company.max_users,
      'products', v_company.max_products,
      'invoices_month', v_company.max_invoices_month,
      'branches', v_company.max_branches,
      'reps', v_company.max_reps
    ),
    'exceeded', to_jsonb(v_exceeded),
    'over_limit', cardinality(v_exceeded) > 0
  );
end;
$function$;
revoke all on function public.company_limit_status(uuid) from public, anon;
grant execute on function public.company_limit_status(uuid) to authenticated, service_role;

-- company_usage(uuid)
CREATE OR REPLACE FUNCTION public.company_usage(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_month_start timestamptz := date_trunc('month', now() at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
begin
  return jsonb_build_object(
    'users',          (select count(*) from public.company_members m where m.company_id = p_company_id and m.is_active),
    'products',       (select count(*) from public.products p where p.company_id = p_company_id),
    'invoices_month', (select count(*) from public.sales s where s.company_id = p_company_id and s.created_at >= v_month_start),
    'branches',       (select count(*) from public.branches b where b.company_id = p_company_id),
    'reps',           (select count(*) from public.sales_reps sr where sr.company_id = p_company_id and sr.is_active)
  );
end;
$function$;
revoke all on function public.company_usage(uuid) from public, anon;
grant execute on function public.company_usage(uuid) to authenticated, service_role;

-- create_employee_user(uuid, text, text, text)
CREATE OR REPLACE FUNCTION public.create_employee_user(p_employee_id uuid, p_login_code text, p_password text, p_role text DEFAULT 'cashier'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_company_id uuid;
  v_full_name  text;
  v_email      text;
  v_user_id    uuid;
  v_member_id  uuid;
  v_code       text;
begin
  -- Validate role
  if p_role not in ('admin', 'manager', 'cashier', 'inventory_clerk') then
    raise exception 'دور غير صالح: %', p_role using errcode = '22023';
  end if;

  -- Normalize code
  v_code := lower(trim(p_login_code));

  -- Find the employee
  select company_id, full_name
    into v_company_id, v_full_name
    from public.employees
   where id = p_employee_id;

  if v_company_id is null then
    raise exception 'الموظف غير موجود' using errcode = '22023';
  end if;

  -- Authorize: caller must be owner or admin of that company
  if not public.has_company_role(
    v_company_id, array['owner', 'admin']
  ) then
    raise exception 'ليس لديك صلاحية لإنشاء حساب لهذا الموظف'
      using errcode = '42501';
  end if;

  -- Reject if the employee already has an account
  if exists (
    select 1 from public.employees
     where id = p_employee_id
       and company_member_id is not null
  ) then
    raise exception 'هذا الموظف لديه حساب بالفعل' using errcode = '23505';
  end if;

  -- Validate code format
  if v_code !~ '^[a-z0-9_-]{3,30}$' then
    raise exception 'الكود يجب أن يكون 3-30 حرف (a-z، 0-9، _، -)'
      using errcode = '22023';
  end if;

  -- Validate password
  if char_length(p_password) < 6 then
    raise exception 'كلمة السر قصيرة جدًا (6 أحرف على الأقل)'
      using errcode = '22023';
  end if;

  v_email := v_code || '@hesaby.local';

  -- Reject if the code is already taken system-wide
  if exists (select 1 from auth.users where lower(email) = v_email) then
    raise exception 'الكود "%" مستخدم بالفعل. اختر كودًا آخر.', p_login_code
      using errcode = '23505';
  end if;

  -- ---- Create auth.users ----
  v_user_id := gen_random_uuid();

  insert into auth.users (
    id,
    instance_id,
    aud,
    role,
    email,
    encrypted_password,
    email_confirmed_at,
    raw_app_meta_data,
    raw_user_meta_data,
    created_at,
    updated_at,
    confirmation_token,
    email_change,
    email_change_token_new,
    recovery_token
  ) values (
    v_user_id,
    '00000000-0000-0000-0000-000000000000',
    'authenticated',
    'authenticated',
    v_email,
    crypt(p_password, gen_salt('bf')),
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('full_name', v_full_name, 'login_code', v_code),
    now(),
    now(),
    '',
    '',
    '',
    ''
  );

  -- ---- Create auth.identities ----
  insert into auth.identities (
    id,
    user_id,
    provider_id,
    identity_data,
    provider,
    last_sign_in_at,
    created_at,
    updated_at
  ) values (
    gen_random_uuid(),
    v_user_id,
    v_user_id::text,
    jsonb_build_object(
      'sub', v_user_id::text,
      'email', v_email,
      'email_verified', true
    ),
    'email',
    now(),
    now(),
    now()
  );

  -- ---- Add company_member ----
  insert into public.company_members (
    company_id, user_id, role, is_active
  ) values (
    v_company_id, v_user_id, p_role, true
  )
  returning id into v_member_id;

  -- ---- Link employee ----
  update public.employees
     set company_member_id = v_member_id,
         login_code        = v_code
   where id = p_employee_id;

  return jsonb_build_object(
    'success', true,
    'user_id', v_user_id,
    'member_id', v_member_id,
    'login_code', v_code
  );
end;
$function$;
revoke all on function public.create_employee_user(uuid, text, text, text) from public, anon;
grant execute on function public.create_employee_user(uuid, text, text, text) to authenticated, service_role;

-- create_invoice_atomic(jsonb)
CREATE OR REPLACE FUNCTION public.create_invoice_atomic(p_invoice jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_invoice_id UUID;
    v_idempotency TEXT;
    v_existing UUID;
    v_type TEXT;
    v_status TEXT;
    v_customer_id UUID;
    v_supplier_id UUID;
    v_item JSONB;
    v_items JSONB;
    v_sign INTEGER;
    v_old_bal NUMERIC;
    v_new_bal NUMERIC;
    v_remaining NUMERIC;
    v_used_bal NUMERIC;
    v_paid NUMERIC;
    v_change NUMERIC;
    v_cash NUMERIC;
    v_transfer NUMERIC;
    v_card NUMERIC;
    v_computed_subtotal NUMERIC := 0;
    v_subtotal NUMERIC;
    v_discount NUMERIC;
    v_total NUMERIC;
    v_invoice_number TEXT;
    v_qty NUMERIC;
    v_price NUMERIC;
    v_methods_total NUMERIC;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    v_invoice_id  := COALESCE((p_invoice->>'id')::uuid, gen_random_uuid());
    v_idempotency := NULLIF(p_invoice->>'idempotency_key', '');
    v_type        := COALESCE(p_invoice->>'type', 'sale');
    v_status      := COALESCE(p_invoice->>'status', 'paid');
    v_customer_id := NULLIF(p_invoice->>'customer_id', '')::uuid;
    v_supplier_id := NULLIF(p_invoice->>'supplier_id', '')::uuid;
    v_items       := COALESCE(p_invoice->'items', '[]'::jsonb);

    IF jsonb_typeof(v_items) <> 'array' THEN
        RAISE EXCEPTION 'items must be array' USING errcode='P0004';
    END IF;

    IF v_idempotency IS NOT NULL THEN
        SELECT id INTO v_existing FROM invoices
         WHERE tenant_id = v_tenant AND idempotency_key = v_idempotency LIMIT 1;
        IF FOUND THEN
            RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
        END IF;
    END IF;

    SELECT id INTO v_existing FROM invoices WHERE id = v_invoice_id;
    IF FOUND THEN
        RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
    END IF;

    FOR v_item IN SELECT * FROM jsonb_array_elements(v_items)
    LOOP
        IF COALESCE(v_item->>'productId', v_item->>'product_id') IS NULL THEN
            RAISE EXCEPTION 'item missing productId' USING errcode='P0005';
        END IF;
        v_qty   := COALESCE((v_item->>'quantity')::numeric, 0);
        v_price := COALESCE((v_item->>'price')::numeric, 0);
        IF v_qty <= 0 THEN
            RAISE EXCEPTION 'quantity must be > 0' USING errcode='P0005';
        END IF;
        IF v_price < 0 THEN
            RAISE EXCEPTION 'price must be >= 0' USING errcode='P0005';
        END IF;
        v_computed_subtotal := v_computed_subtotal + (v_qty * v_price);
    END LOOP;
    v_computed_subtotal := ROUND(v_computed_subtotal, 2);

    v_subtotal := COALESCE((p_invoice->>'subtotal')::numeric, 0);
    v_discount := COALESCE((p_invoice->>'discount')::numeric, 0);
    v_total    := COALESCE((p_invoice->>'total')::numeric, 0);

    IF ABS(v_subtotal - v_computed_subtotal) > 0.01 THEN
        RAISE EXCEPTION 'subtotal mismatch: computed %, provided %',
            v_computed_subtotal, v_subtotal USING errcode='P0006';
    END IF;
    IF v_discount < 0 OR v_discount > v_computed_subtotal THEN
        RAISE EXCEPTION 'invalid discount' USING errcode='P0006';
    END IF;
    IF ABS(v_total - (v_computed_subtotal - v_discount)) > 0.01 THEN
        RAISE EXCEPTION 'total mismatch: expected %, provided %',
            (v_computed_subtotal - v_discount), v_total USING errcode='P0006';
    END IF;

    v_cash     := COALESCE((p_invoice->>'cash_paid')::numeric, 0);
    v_transfer := COALESCE((p_invoice->>'transfer_paid')::numeric, 0);
    v_card     := COALESCE((p_invoice->>'card_paid')::numeric, 0);
    v_used_bal := COALESCE((p_invoice->>'used_balance')::numeric, 0);
    v_paid     := COALESCE((p_invoice->>'paid')::numeric, 0);
    v_remaining := COALESCE((p_invoice->>'remaining')::numeric, 0);
    v_change   := COALESCE((p_invoice->>'change_amount')::numeric, 0);

    IF v_remaining > 0 AND v_customer_id IS NULL THEN
        RAISE EXCEPTION 'remaining > 0 requires customer_id' USING errcode='P0006';
    END IF;

    IF v_status NOT IN ('held','voided') THEN
        IF ABS((v_paid + v_remaining) - v_total) > 0.01 THEN
            RAISE EXCEPTION 'paid+remaining mismatch: paid=%, remaining=%, total=%',
                v_paid, v_remaining, v_total USING errcode='P0006';
        END IF;

        v_methods_total := v_cash + v_transfer + v_card + v_used_bal;
        IF ABS(v_methods_total - (v_paid + v_change)) > 0.01 THEN
            RAISE EXCEPTION 'payment methods mismatch: methods=%, paid=%, change=%',
                v_methods_total, v_paid, v_change USING errcode='P0006';
        END IF;
    END IF;

    v_invoice_number := NULLIF(trim(COALESCE(p_invoice->>'invoice_number', '')), '');
    IF v_invoice_number IS NULL THEN
        v_invoice_number := next_invoice_number(p_invoice->>'device_id');
    END IF;

    INSERT INTO invoices (
        id, tenant_id, invoice_number, type, date,
        customer_id, customer_name, supplier_id, supplier_name,
        items, subtotal, discount, total,
        cash_paid, transfer_paid, card_paid, used_balance,
        paid, remaining, change_amount, payment_method, status,
        notes, created_by, device_id, idempotency_key, synced_at
    ) VALUES (
        v_invoice_id, v_tenant, v_invoice_number, v_type,
        COALESCE((p_invoice->>'date')::date, CURRENT_DATE),
        v_customer_id, p_invoice->>'customer_name',
        v_supplier_id, p_invoice->>'supplier_name',
        v_items, v_computed_subtotal, v_discount, v_total,
        v_cash, v_transfer, v_card, v_used_bal,
        v_paid, v_remaining, v_change,
        COALESCE(p_invoice->>'payment_method', 'cash'),
        v_status,
        p_invoice->>'notes',
        auth.uid(),
        p_invoice->>'device_id',
        v_idempotency,
        NOW()
    );

    IF v_status <> 'held' THEN
        v_sign := CASE
            WHEN v_type = 'sale'            THEN -1
            WHEN v_type = 'purchase'        THEN  1
            WHEN v_type = 'return_sale'     THEN  1
            WHEN v_type = 'return_purchase' THEN -1
            ELSE 0
        END;

        IF v_sign <> 0 THEN
            FOR v_item IN
                SELECT * FROM jsonb_array_elements(v_items)
                ORDER BY COALESCE(value->>'productId', value->>'product_id')
            LOOP
                PERFORM apply_stock_delta(
                    (COALESCE(v_item->>'productId', v_item->>'product_id'))::uuid,
                    COALESCE(v_item->>'unitName', v_item->>'unit_name'),
                    v_sign * (COALESCE((v_item->>'quantity')::numeric, 0)),
                    v_type,
                    v_invoice_id, 'invoice', NULL,
                    p_invoice->>'device_id'
                );
            END LOOP;
        END IF;
    END IF;

    IF v_customer_id IS NOT NULL AND v_type IN ('sale','return_sale') THEN
        SELECT balance INTO v_old_bal FROM parties
         WHERE id = v_customer_id AND tenant_id = v_tenant FOR UPDATE;

        IF FOUND THEN
            IF v_type = 'sale' THEN
                v_new_bal := v_old_bal - v_remaining - v_used_bal;
            ELSE
                v_new_bal := v_old_bal + v_total;
            END IF;

            UPDATE parties
               SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
             WHERE id = v_customer_id;
        END IF;
    END IF;

    IF v_supplier_id IS NOT NULL AND v_type IN ('purchase','return_purchase') THEN
        SELECT balance INTO v_old_bal FROM parties
         WHERE id = v_supplier_id AND tenant_id = v_tenant FOR UPDATE;

        IF FOUND THEN
            IF v_type = 'purchase' THEN
                v_new_bal := v_old_bal + (v_total - v_paid);
            ELSE
                v_new_bal := v_old_bal - v_total;
            END IF;

            UPDATE parties
               SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
             WHERE id = v_supplier_id;
        END IF;
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'id', v_invoice_id,
        'invoice_number', v_invoice_number
    );
END;
$function$;
revoke all on function public.create_invoice_atomic(jsonb) from public, anon;
grant execute on function public.create_invoice_atomic(jsonb) to authenticated, service_role;

-- create_my_company(text)
CREATE OR REPLACE FUNCTION public.create_my_company(p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user_id    uuid;
  v_company_id uuid;
begin
  -- ---- 1) Identity ----
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Not authenticated'
      using errcode = '42501';
  end if;

  -- ---- 2) Input validation ----
  if p_name is null or char_length(trim(p_name)) < 1 then
    raise exception 'Company name is required'
      using errcode = '22023';
  end if;

  if char_length(trim(p_name)) > 200 then
    raise exception 'Company name is too long (max 200 characters)'
      using errcode = '22023';
  end if;

  -- ---- 3) Idempotency guard ----
  -- One owned company per user through this RPC. Team members who join via
  -- an invitation keep using the invite flow, not this function.
  if exists (
    select 1
      from public.company_members
     where user_id    = v_user_id
       and role       = 'owner'
       and is_active  = true
  ) then
    raise exception 'User already owns a company'
      using errcode = '23505';
  end if;

  -- ---- 4) Create the company ----
  insert into public.companies (name)
  values (trim(p_name))
  returning id into v_company_id;

  -- ---- 5) Owner membership ----
  insert into public.company_members (company_id, user_id, role)
  values (v_company_id, v_user_id, 'owner');

  -- ---- 6) Default branch ----
  -- The POS and most flows require at least one active branch. We create a
  -- sensible default so the user is immediately productive.
  insert into public.branches (company_id, name)
  values (v_company_id, 'الفرع الرئيسي');

  return v_company_id;
end;
$function$;
revoke all on function public.create_my_company(text) from public, anon;
grant execute on function public.create_my_company(text) to authenticated, service_role;

-- create_my_tenant(text)
CREATE OR REPLACE FUNCTION public.create_my_tenant(p_tenant_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant_id UUID;
    v_user_id UUID;
    v_existing_tenant UUID;
    v_profile_exists BOOLEAN;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated' USING errcode='P0001';
    END IF;

    IF p_tenant_name IS NULL OR length(trim(p_tenant_name)) = 0 THEN
        RAISE EXCEPTION 'Tenant name required' USING errcode='P0004';
    END IF;

    SELECT EXISTS (SELECT 1 FROM profiles WHERE id = v_user_id)
      INTO v_profile_exists;

    IF NOT v_profile_exists THEN
        RAISE EXCEPTION 'User profile not found. Try again in a moment.'
            USING errcode='P0004';
    END IF;

    SELECT tenant_id INTO v_existing_tenant FROM profiles WHERE id = v_user_id;
    IF v_existing_tenant IS NOT NULL THEN
        RAISE EXCEPTION 'User already has a tenant' USING errcode='P0004';
    END IF;

    INSERT INTO tenants (name) VALUES (trim(p_tenant_name))
    RETURNING id INTO v_tenant_id;

    UPDATE profiles
       SET tenant_id = v_tenant_id,
           role = 'admin',
           updated_at = NOW()
     WHERE id = v_user_id;

    INSERT INTO settings (tenant_id, data) VALUES (v_tenant_id, '{}'::jsonb)
    ON CONFLICT (tenant_id) DO NOTHING;

    RETURN v_tenant_id;
END;
$function$;
revoke all on function public.create_my_tenant(text) from public, anon;
grant execute on function public.create_my_tenant(text) to authenticated, service_role;

-- create_purchase_invoice(jsonb)
CREATE OR REPLACE FUNCTION public.create_purchase_invoice(p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_invoice_id UUID;
BEGIN
    v_invoice_id := COALESCE((p_data->>'id')::UUID, gen_random_uuid());

    INSERT INTO invoices (
        id, tenant_id, invoice_number, type, date,
        "supplierId", items,
        subtotal, discount, total,
        cash_paid, transfer_paid, paid, remaining,
        status, notes, created_by
    ) VALUES (
        v_invoice_id,
        (p_data->>'tenant_id')::UUID,
        p_data->>'invoice_number',
        'purchase',
        COALESCE((p_data->>'date')::DATE, CURRENT_DATE),
        NULLIF(p_data->>'supplierId', '')::UUID,
        COALESCE(p_data->'items', '[]'::jsonb),
        COALESCE((p_data->>'subtotal')::NUMERIC, 0),
        COALESCE((p_data->>'discount')::NUMERIC, 0),
        COALESCE((p_data->>'total')::NUMERIC, 0),
        COALESCE((p_data->>'cash_paid')::NUMERIC, 0),
        COALESCE((p_data->>'transfer_paid')::NUMERIC, 0),
        COALESCE((p_data->>'paid')::NUMERIC, 0),
        COALESCE((p_data->>'remaining')::NUMERIC, 0),
        COALESCE(p_data->>'status', 'paid'),
        p_data->>'notes',
        (p_data->>'created_by')::UUID
    );

    RETURN jsonb_build_object('success', true, 'id', v_invoice_id, 'invoice_number', p_data->>'invoice_number');
EXCEPTION WHEN OTHERS THEN
    RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$function$;
revoke all on function public.create_purchase_invoice(jsonb) from public, anon;
grant execute on function public.create_purchase_invoice(jsonb) to authenticated, service_role;

-- create_purchase_with_payment(uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text)
CREATE OR REPLACE FUNCTION public.create_purchase_with_payment(p_company_id uuid, p_branch_id uuid, p_supplier_id uuid, p_purchase_date date, p_items jsonb, p_discount numeric DEFAULT 0, p_tax_amount numeric DEFAULT 0, p_paid_amount numeric DEFAULT 0, p_payment_method text DEFAULT 'cash'::text, p_notes text DEFAULT NULL::text, p_invoice_number text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor        uuid := auth.uid();
  v_invoice      text;
  v_purchase_id  uuid;
  v_item         jsonb;
  v_paid         numeric(15,4) := coalesce(p_paid_amount, 0);
  v_total        numeric(15,4);
begin
  if v_actor is null then
    raise exception using errcode = 'P0001', message = 'not_authenticated';
  end if;

  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception using errcode = 'P0001', message = 'permission_denied';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception using errcode = 'P0001', message = 'purchase_without_items';
  end if;

  if v_paid < 0 then
    raise exception using errcode = 'P0001', message = 'paid_amount_negative';
  end if;

  v_invoice := nullif(btrim(coalesce(p_invoice_number, '')), '');
  if v_invoice is null then
    v_invoice := public.next_purchase_invoice_number(p_company_id);
  end if;

  insert into public.purchases (
    company_id, branch_id, supplier_id, purchase_date, invoice_number,
    discount, tax_amount, paid_amount, payment_method, notes, status, created_by
  ) values (
    p_company_id, p_branch_id, p_supplier_id, p_purchase_date, v_invoice,
    coalesce(p_discount, 0), coalesce(p_tax_amount, 0), 0,
    coalesce(p_payment_method, 'cash'),
    nullif(btrim(coalesce(p_notes, '')), ''), 'draft', v_actor
  )
  returning id into v_purchase_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    insert into public.purchase_items (
      company_id, purchase_id, product_id, unit_id,
      quantity, unit_cost, line_total, notes
    ) values (
      p_company_id,
      v_purchase_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_cost')::numeric,
      (v_item->>'quantity')::numeric * (v_item->>'unit_cost')::numeric,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  select total into v_total from public.purchases where id = v_purchase_id;

  if v_paid > coalesce(v_total, 0) then
    raise exception using
      errcode = 'P0001',
      message = 'paid_amount_exceeds_total',
      detail  = format('paid %s > total %s', v_paid, v_total);
  end if;

  if v_paid > 0 then
    insert into public.supplier_payments (
      company_id, supplier_id, purchase_id, amount, payment_method,
      payment_date, notes, created_by
    ) values (
      p_company_id, p_supplier_id, v_purchase_id, v_paid,
      coalesce(p_payment_method, 'cash'), p_purchase_date,
      'دفعة عند الإنشاء', v_actor
    );

    update public.purchases
       set paid_amount = v_paid
     where id = v_purchase_id;
  end if;

  update public.purchases
     set status = 'confirmed'
   where id = v_purchase_id;

  return v_purchase_id;
end;
$function$;
revoke all on function public.create_purchase_with_payment(uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text) from public, anon;
grant execute on function public.create_purchase_with_payment(uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text) to authenticated, service_role;

-- current_user_is_admin()
CREATE OR REPLACE FUNCTION public.current_user_is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
AS $function$
  SELECT COALESCE(
    (SELECT is_platform_admin FROM public.profiles WHERE user_id = auth.uid()),
    false
  );
$function$;
revoke all on function public.current_user_is_admin() from public, anon;
grant execute on function public.current_user_is_admin() to authenticated, service_role;

-- delete_tenant(uuid)
CREATE OR REPLACE FUNCTION public.delete_tenant(p_tenant_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
    delete from public.tenants where id = p_tenant_id;
end;
$function$;
revoke all on function public.delete_tenant(uuid) from public, anon;
grant execute on function public.delete_tenant(uuid) to authenticated, service_role;

-- get_all_tenants_data()
CREATE OR REPLACE FUNCTION public.get_all_tenants_data()
 RETURNS TABLE(id uuid, name text, email text, plan text, expires_at date, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
    return query
    select t.id, t.name, p.email, t.plan, t.expires_at, t.created_at
    from public.tenants t
    left join public.profiles p on p.tenant_id = t.id and p.role = 'admin'
    order by t.created_at desc;
end;
$function$;
revoke all on function public.get_all_tenants_data() from public, anon;
grant execute on function public.get_all_tenants_data() to authenticated, service_role;

-- get_customer_invoices(uuid, uuid, integer)
CREATE OR REPLACE FUNCTION public.get_customer_invoices(p_company_id uuid, p_customer_id uuid, p_limit integer DEFAULT 20)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, paid_at_sale numeric, payment_status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.paid_amount as paid_at_sale, s.payment_status
    from public.sales s
    where s.company_id   = p_company_id
      and s.customer_id  = p_customer_id
      and s.status       = 'confirmed'
    order by s.sale_date desc
    limit coalesce(p_limit, 20);
end;
$function$;
revoke all on function public.get_customer_invoices(uuid, uuid, integer) from public, anon;
grant execute on function public.get_customer_invoices(uuid, uuid, integer) to authenticated, service_role;

-- get_customer_unpaid_invoices(uuid, uuid)
CREATE OR REPLACE FUNCTION public.get_customer_unpaid_invoices(p_company_id uuid, p_customer_id uuid)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, paid_amount numeric, remaining numeric, payment_status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.paid_amount,
      (s.total - s.paid_amount) as remaining,
      s.payment_status
    from public.sales s
    where s.company_id    = p_company_id
      and s.customer_id   = p_customer_id
      and s.status        = 'confirmed'
      and s.paid_amount   < s.total
    order by s.sale_date asc;
end;
$function$;
revoke all on function public.get_customer_unpaid_invoices(uuid, uuid) from public, anon;
grant execute on function public.get_customer_unpaid_invoices(uuid, uuid) to authenticated, service_role;

-- get_my_role()
CREATE OR REPLACE FUNCTION public.get_my_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
    SELECT role FROM public.profiles WHERE id = auth.uid();
$function$;
revoke all on function public.get_my_role() from public, anon;
grant execute on function public.get_my_role() to authenticated, service_role;

-- get_my_tenant_id()
CREATE OR REPLACE FUNCTION public.get_my_tenant_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select nullif(
    current_setting('request.jwt.claims', true)::jsonb
      -> 'app_metadata' ->> 'tenant_id',
    ''
  )::uuid;
$function$;
revoke all on function public.get_my_tenant_id() from public, anon;
grant execute on function public.get_my_tenant_id() to authenticated, service_role;

-- get_pos_catalogue(uuid, uuid)
CREATE OR REPLACE FUNCTION public.get_pos_catalogue(p_company_id uuid, p_branch_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, default_unit_id uuid, default_unit_name text, default_price numeric, min_price numeric, max_price numeric, barcode text, sku text, stock_qty numeric, extra_units jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      p.id, p.name, p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price, p.max_selling_price,
      p.barcode, p.sku,
      coalesce((
        select ib.quantity_on_hand from inventory_balances ib
        where ib.product_id = p.id and ib.branch_id = p_branch_id limit 1
      ), 0),
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id, 'unit_id', pu.unit_id, 'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from product_units pu
        join units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb)
    from products p
    left join units du on du.id = p.default_unit_id
    where p.company_id = p_company_id and p.is_active = true
    order by p.name;
end;
$function$;
revoke all on function public.get_pos_catalogue(uuid, uuid) from public, anon;
grant execute on function public.get_pos_catalogue(uuid, uuid) to authenticated, service_role;

-- get_pos_customers(uuid)
CREATE OR REPLACE FUNCTION public.get_pos_customers(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, phone text, balance numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select c.id, c.name, c.phone, coalesce(c.balance, 0)
    from customers c
    where c.company_id = p_company_id and c.is_active = true
    order by c.name;
end;
$function$;
revoke all on function public.get_pos_customers(uuid) from public, anon;
grant execute on function public.get_pos_customers(uuid) to authenticated, service_role;

-- get_returnable_sale_items(uuid, uuid)
CREATE OR REPLACE FUNCTION public.get_returnable_sale_items(p_company_id uuid, p_sale_id uuid)
 RETURNS TABLE(id uuid, product_id uuid, product_name text, unit_id uuid, unit_name text, quantity numeric, already_returned numeric, unit_price numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      si.id, si.product_id, p.name as product_name,
      si.unit_id, u.name as unit_name, si.quantity,
      coalesce((
        select sum(sri.quantity)
        from public.sale_return_items sri
        join public.sale_returns sr on sr.id = sri.return_id
        where sri.sale_item_id = si.id and sr.status = 'confirmed'
      ), 0) as already_returned,
      si.unit_price
    from public.sale_items si
    join public.products p on p.id = si.product_id
    left join public.units u on u.id = si.unit_id
    where si.sale_id    = p_sale_id
      and si.company_id = p_company_id;
end;
$function$;
revoke all on function public.get_returnable_sale_items(uuid, uuid) from public, anon;
grant execute on function public.get_returnable_sale_items(uuid, uuid) to authenticated, service_role;

-- get_returnable_sales(uuid, uuid, integer)
CREATE OR REPLACE FUNCTION public.get_returnable_sales(p_company_id uuid, p_customer_id uuid, p_limit integer DEFAULT 20)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, customer_id uuid, customer_name text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.customer_id, c.name
    from public.sales s
    left join public.customers c
      on c.id = s.customer_id and c.company_id = s.company_id
    where s.company_id  = p_company_id
      and s.customer_id = p_customer_id
      and s.status      = 'confirmed'
    order by s.sale_date desc
    limit coalesce(p_limit, 20);
end;
$function$;
revoke all on function public.get_returnable_sales(uuid, uuid, integer) from public, anon;
grant execute on function public.get_returnable_sales(uuid, uuid, integer) to authenticated, service_role;

-- get_super_admin_overview()
CREATE OR REPLACE FUNCTION public.get_super_admin_overview()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_is_admin boolean;
    v_total_companies int;
    v_active_companies int;
    v_suspended_companies int;
    v_total_users int;
    v_total_invoices int;
    v_total_revenue numeric;
    v_total_expenses numeric;
    v_net_profit numeric;
    v_recent_companies json;
BEGIN
    SELECT is_platform_admin INTO v_is_admin FROM public.profiles WHERE user_id = auth.uid();
    IF NOT COALESCE(v_is_admin, false) THEN
        RAISE EXCEPTION 'Access denied. Platform admin only.';
    END IF;

    SELECT count(*) INTO v_total_companies FROM public.companies;
    SELECT count(*) INTO v_active_companies FROM public.companies WHERE is_active = true;
    SELECT count(*) INTO v_suspended_companies FROM public.companies WHERE is_active = false;
    
    SELECT count(*) INTO v_total_users FROM auth.users;
    SELECT count(*) INTO v_total_invoices FROM public.sales;

    -- الإيرادات
    SELECT COALESCE(sum(amount), 0) INTO v_total_revenue FROM public.subscription_payments;
    
    -- المصروفات
    SELECT COALESCE(sum(amount), 0) INTO v_total_expenses FROM public.operating_expenses;
    
    -- صافي الربح
    v_net_profit := v_total_revenue - v_total_expenses;

    SELECT json_agg(t) INTO v_recent_companies
    FROM (
        SELECT id, name, created_at, is_active
        FROM public.companies
        ORDER BY created_at DESC
        LIMIT 5
    ) t;

    RETURN json_build_object(
        'total_companies', v_total_companies,
        'active_companies', v_active_companies,
        'suspended_companies', v_suspended_companies,
        'total_users', v_total_users,
        'total_invoices', v_total_invoices,
        'total_revenue', v_total_revenue,
        'total_expenses', v_total_expenses,
        'net_profit', v_net_profit,
        'recent_companies', COALESCE(v_recent_companies, '[]'::json)
    );
END;
$function$;
revoke all on function public.get_super_admin_overview() from public, anon;
grant execute on function public.get_super_admin_overview() to authenticated, service_role;

-- get_user_tenant_id()
CREATE OR REPLACE FUNCTION public.get_user_tenant_id()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare
    v_tenant_id uuid;
begin
    select tenant_id into v_tenant_id
    from public.profiles
    where id = auth.uid();
    return v_tenant_id;
end;
$function$;
revoke all on function public.get_user_tenant_id() from public, anon;
grant execute on function public.get_user_tenant_id() to authenticated, service_role;

-- guard_company_member_role()
CREATE OR REPLACE FUNCTION public.guard_company_member_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Migrations, service role and SQL editor run without a user session.
  if auth.uid() is null then
    return new;
  end if;

  if public.is_platform_admin() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.role = 'owner' then
      -- Bootstrap: the first member of a brand-new company (signup flow).
      if not exists (
        select 1 from public.company_members cm
         where cm.company_id = new.company_id
      ) then
        return new;
      end if;

      if not public.has_company_role(new.company_id, array['owner']) then
        raise exception 'Only an owner can grant the owner role'
          using errcode = 'insufficient_privilege';
      end if;
    end if;
    return new;
  end if;

  -- UPDATE: moving a member to or from the owner role requires an owner.
  if new.role is distinct from old.role
     and (new.role = 'owner' or old.role = 'owner')
     and not public.has_company_role(new.company_id, array['owner']) then
    raise exception 'Only an owner can change the owner role'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$function$;
revoke all on function public.guard_company_member_role() from public, anon;
grant execute on function public.guard_company_member_role() to authenticated, service_role;

-- guard_role_change()
CREATE OR REPLACE FUNCTION public.guard_role_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Only concern ourselves with changes to the role.
  if new.role is not distinct from old.role then
    return new;
  end if;

  -- Direct DB access is always allowed.
  if auth.uid() is null then
    return new;
  end if;

  -- Promote-to-owner requires an existing owner in the same company.
  if new.role = 'owner' then
    if not exists (
      select 1
        from public.company_members m
       where m.company_id = new.company_id
         and m.user_id    = auth.uid()
         and m.is_active  = true
         and m.role       = 'owner'
    ) then
      raise exception
        'Only an existing owner can grant the owner role'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  -- Demote-from-owner also requires an existing owner (prevents removing
  -- the last owner implicitly; `guard_last_active_owner` covers the
  -- "leave zero owners" case separately).
  if old.role = 'owner' and new.role <> 'owner' then
    if not exists (
      select 1
        from public.company_members m
       where m.company_id = new.company_id
         and m.user_id    = auth.uid()
         and m.is_active  = true
         and m.role       = 'owner'
    ) then
      raise exception
        'Only an existing owner can remove the owner role'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  return new;
end;
$function$;
revoke all on function public.guard_role_change() from public, anon;
grant execute on function public.guard_role_change() to authenticated, service_role;

-- is_admin()
CREATE OR REPLACE FUNCTION public.is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select exists (
    select 1
      from public.admin_staff s
     where s.user_id = auth.uid()
       and s.is_active
  );
$function$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated, service_role;

-- is_super_admin()
CREATE OR REPLACE FUNCTION public.is_super_admin()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare
    v_role text;
begin
    select role into v_role
    from public.profiles
    where id = auth.uid();
    return v_role = 'super_admin';
end;
$function$;
revoke all on function public.is_super_admin() from public, anon;
grant execute on function public.is_super_admin() to authenticated, service_role;

-- next_invoice_number()
CREATE OR REPLACE FUNCTION public.next_invoice_number()
 RETURNS text
 LANGUAGE plpgsql
AS $function$
DECLARE
    year_prefix TEXT;
    current_val INTEGER;
BEGIN
    year_prefix := to_char(CURRENT_DATE, 'YY');

    -- قفل الصف للعام الحالي لمنع التكرار
    INSERT INTO sequences (name, value)
    VALUES (year_prefix, 1)
    ON CONFLICT (name)
    DO UPDATE SET value = sequences.value + 1
    RETURNING value INTO current_val;

    RETURN year_prefix || '-' || LPAD(current_val::TEXT, 4, '0');
END;
$function$;
revoke all on function public.next_invoice_number() from public, anon;
grant execute on function public.next_invoice_number() to authenticated, service_role;

-- next_invoice_number(uuid)
CREATE OR REPLACE FUNCTION public.next_invoice_number(p_tenant_id uuid)
 RETURNS text
 LANGUAGE plpgsql
AS $function$
DECLARE
    year_part TEXT;
    counter INT;
BEGIN
    year_part := TO_CHAR(NOW(), 'YY');
    SELECT COUNT(*) + 1 INTO counter FROM invoices WHERE tenant_id = p_tenant_id;
    RETURN year_part || '-' || LPAD(counter::TEXT, 4, '0');
END;
$function$;
revoke all on function public.next_invoice_number(uuid) from public, anon;
grant execute on function public.next_invoice_number(uuid) to authenticated, service_role;

-- next_invoice_number(text)
CREATE OR REPLACE FUNCTION public.next_invoice_number(p_device_id text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_next BIGINT;
    v_year TEXT;
    v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN
        RAISE EXCEPTION 'No tenant' USING errcode='P0001';
    END IF;

    v_year := TO_CHAR(NOW(), 'YY');

    -- عداد واحد لكل مستأجر/سنة (device_id ثابت = 'GLOBAL')
    INSERT INTO invoice_counters (tenant_id, year, device_id, last_number)
    VALUES (v_tenant, v_year, 'GLOBAL', 1)
    ON CONFLICT (tenant_id, year, device_id)
    DO UPDATE SET last_number = invoice_counters.last_number + 1,
                  updated_at = NOW()
    RETURNING last_number INTO v_next;

    RETURN 'INV-' || v_year || '-' || LPAD(v_next::TEXT, 5, '0');
END;
$function$;
revoke all on function public.next_invoice_number(text) from public, anon;
grant execute on function public.next_invoice_number(text) to authenticated, service_role;

-- next_sale_invoice_number(uuid)
CREATE OR REPLACE FUNCTION public.next_sale_invoice_number(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_year int := extract(year from now())::int;
  v_next bigint;
begin
  insert into public.company_invoice_counters (company_id, year, last_sale_number)
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_sale_number = public.company_invoice_counters.last_sale_number + 1,
        updated_at = now()
  returning last_sale_number into v_next;

  return 'INV-' || v_year || '-' || lpad(v_next::text, 4, '0');
end;
$function$;
revoke all on function public.next_sale_invoice_number(uuid) from public, anon;
grant execute on function public.next_sale_invoice_number(uuid) to authenticated, service_role;

-- next_sale_return_number(uuid)
CREATE OR REPLACE FUNCTION public.next_sale_return_number(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_year int := extract(year from now())::int;
  v_next bigint;
begin
  insert into public.company_invoice_counters
    (company_id, year, last_sale_number, last_return_number)
  values
    (p_company_id, v_year, 0, 1)
  on conflict (company_id, year) do update
    set last_return_number =
          public.company_invoice_counters.last_return_number + 1,
        updated_at = now()
  returning last_return_number into v_next;

  return 'RET-' || v_year || '-' || lpad(v_next::text, 4, '0');
end;
$function$;
revoke all on function public.next_sale_return_number(uuid) from public, anon;
grant execute on function public.next_sale_return_number(uuid) to authenticated, service_role;

-- next_sequence(text)
CREATE OR REPLACE FUNCTION public.next_sequence(p_name text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_next BIGINT; v_year TEXT; v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;
    v_year := TO_CHAR(NOW(), 'YY');
    INSERT INTO sequences (tenant_id, name, current_value, updated_at)
    VALUES (v_tenant, p_name, 1, NOW())
    ON CONFLICT (tenant_id, name)
    DO UPDATE SET current_value = sequences.current_value + 1, updated_at = NOW()
    RETURNING current_value INTO v_next;
    RETURN v_year || '-' || LPAD(v_next::TEXT, 4, '0');
END;
$function$;
revoke all on function public.next_sequence(text) from public, anon;
grant execute on function public.next_sequence(text) to authenticated, service_role;

-- pg_apply_template(text, jsonb, jsonb)
CREATE OR REPLACE FUNCTION public.pg_apply_template(p_template text, p_config jsonb, p_secrets jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_out text := coalesce(p_template, '');
  v_key text;
begin
  for v_key in select jsonb_object_keys(coalesce(p_config, '{}'::jsonb)) loop
    v_out := replace(v_out, '{{config:' || v_key || '}}', coalesce(p_config ->> v_key, ''));
  end loop;
  for v_key in select jsonb_object_keys(coalesce(p_secrets, '{}'::jsonb)) loop
    v_out := replace(v_out, '{{secret:' || v_key || '}}', coalesce(p_secrets ->> v_key, ''));
  end loop;
  return v_out;
end;
$function$;
revoke all on function public.pg_apply_template(text, jsonb, jsonb) from public, anon;
grant execute on function public.pg_apply_template(text, jsonb, jsonb) to authenticated, service_role;

-- push_dispatch_reconcile()
CREATE OR REPLACE FUNCTION public.push_dispatch_reconcile()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'net'
AS $function$
declare
  v_n int;
begin
  with upd as (
    update public.push_dispatch_log l
       set status_code = r.status_code,
           response    = case
                           when r.content is null or btrim(r.content) = '' then null
                           else r.content::jsonb
                         end,
           state       = case
                           when r.timed_out then 'timeout'
                           when r.status_code is null then 'error'
                           when r.status_code between 200 and 299 then 'ok'
                           else 'http_error'
                         end,
           reason      = coalesce(r.error_msg, l.reason),
           updated_at  = now()
      from net._http_response r
     where l.request_id = r.id
       and l.state = 'queued'
    returning 1
  )
  select count(*) into v_n from upd;

  return v_n;
end;
$function$;
revoke all on function public.push_dispatch_reconcile() from public, anon;
grant execute on function public.push_dispatch_reconcile() to authenticated, service_role;

-- register_device(text, text, text, text)
CREATE OR REPLACE FUNCTION public.register_device(p_device_key text, p_platform text DEFAULT NULL::text, p_app text DEFAULT NULL::text, p_app_version text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user    uuid := auth.uid();
  v_limit   int;
  v_count   int;
  v_device  public.user_devices;
  v_blocked boolean;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_device_key is null or length(trim(p_device_key)) < 8 then
    raise exception 'device key required' using errcode = '22023';
  end if;

  select coalesce((value #>> '{}')::int, 3) into v_limit
    from public.platform_settings where key = 'devices.max_per_user';
  v_limit := coalesce(v_limit, 3);

  select * into v_device
    from public.user_devices
   where user_id = v_user and device_key = p_device_key;

  if v_device.id is not null and v_device.is_blocked then
    raise exception 'device_blocked' using errcode = '42501';
  end if;

  if v_device.id is null then
    select count(*) into v_count
      from public.user_devices
     where user_id = v_user and not is_blocked;

    if v_count >= v_limit then
      raise exception 'device_limit_reached: % أجهزة مسجلة والحد %', v_count, v_limit
        using errcode = '42501';
    end if;
  end if;

  insert into public.user_devices (user_id, device_key, platform, app, app_version, last_seen_at, last_ip)
  values (
    v_user, p_device_key, p_platform, p_app, p_app_version, now(),
    public.request_header('x-forwarded-for')::inet
  )
  on conflict (user_id, device_key) do update
    set last_seen_at = now(),
        app_version  = coalesce(excluded.app_version, public.user_devices.app_version),
        platform     = coalesce(excluded.platform, public.user_devices.platform),
        app          = coalesce(excluded.app, public.user_devices.app),
        last_ip      = coalesce(excluded.last_ip, public.user_devices.last_ip)
  returning * into v_device;

  return jsonb_build_object(
    'device_id', v_device.id,
    'blocked',   v_device.is_blocked,
    'limit',     v_limit
  );
end;
$function$;
revoke all on function public.register_device(text, text, text, text) from public, anon;
grant execute on function public.register_device(text, text, text, text) to authenticated, service_role;

-- register_device_token(text, text, text)
CREATE OR REPLACE FUNCTION public.register_device_token(p_token text, p_platform text, p_app text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_token text := btrim(coalesce(p_token, ''));
  v_moved integer := 0;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  if v_token = '' then
    raise exception 'Empty token' using errcode = '22023';
  end if;
  if p_platform not in ('web', 'android') then
    raise exception 'Invalid platform: %', p_platform using errcode = '22023';
  end if;
  if p_app not in ('hesaby', 'rep') then
    raise exception 'Invalid app: %', p_app using errcode = '22023';
  end if;

  -- التسليم: صف بنفس التوكن لحساب تاني بيتشال، والتوكن بيتسجل للحالي.
  delete from public.device_tokens
  where token = v_token
    and user_id <> v_uid;
  get diagnostics v_moved = row_count;

  insert into public.device_tokens (user_id, token, platform, app, last_seen_at)
  values (v_uid, v_token, p_platform, p_app, now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        app = excluded.app,
        last_seen_at = now();

  return jsonb_build_object('ok', true, 'moved', v_moved);
end
$function$;
revoke all on function public.register_device_token(text, text, text) from public, anon;
grant execute on function public.register_device_token(text, text, text) to authenticated, service_role;

-- rls_auto_enable()
CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$;
revoke all on function public.rls_auto_enable() from public, anon;
grant execute on function public.rls_auto_enable() to authenticated, service_role;

-- subscription_apply_core(uuid, text, text)
CREATE OR REPLACE FUNCTION public.subscription_apply_core(p_payment_id uuid, p_source text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_pay      public.subscription_payments;
  v_plan     public.subscription_plans;
  v_company  public.companies;
  v_before   jsonb;
  v_after    jsonb;
  v_until    timestamptz;
  v_lifetime boolean;
  v_touched  uuid;
begin
  select * into v_pay
    from public.subscription_payments
   where id = p_payment_id
     for update;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.applied_at is not null then
    select c.subscribed_until into v_until
      from public.companies c where c.id = v_pay.company_id;
    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'payment_id', p_payment_id,
      'company_id', v_pay.company_id,
      'subscribed_until', v_until
    );
  end if;
  if v_pay.status <> 'received' then
    raise exception 'payment_not_received' using errcode = '22023';
  end if;
  if v_pay.plan_id is null then
    raise exception 'payment_without_plan' using errcode = '22023';
  end if;
  select * into v_plan from public.subscription_plans where id = v_pay.plan_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  select * into v_company from public.companies where id = v_pay.company_id;
  if not found then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;
  v_lifetime := (v_plan.billing_cycle = 'lifetime' or v_plan.duration_days is null);
  v_until := case
               when v_lifetime then timestamptz '2100-01-30 00:00:00+00'
               when v_pay.period_end is not null then v_pay.period_end::timestamptz
               else greatest(coalesce(v_company.subscribed_until, now()), now())
                    + (v_plan.duration_days * interval '1 day')
             end;
  v_before := jsonb_build_object(
    'subscription_status', v_company.subscription_status,
    'plan_id',             v_company.plan_id,
    'subscribed_until',    v_company.subscribed_until,
    'billing_cycle',       v_company.billing_cycle,
    'is_lifetime',         v_company.is_lifetime,
    'max_users',           v_company.max_users,
    'max_branches',        v_company.max_branches,
    'max_products',        v_company.max_products,
    'max_invoices_month',  v_company.max_invoices_month,
    'max_reps',            v_company.max_reps,
    'max_devices',         v_company.max_devices
  );
  update public.companies
     set subscription_status     = 'active',
         plan_id                 = coalesce(v_plan.tier, plan_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = case when v_lifetime then billing_cycle
                                        else v_plan.billing_cycle end,
         is_lifetime             = v_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         max_users               = v_plan.max_users,
         max_branches            = v_plan.max_branches,
         max_products            = v_plan.max_products,
         max_invoices_month      = v_plan.max_invoices_month,
         max_reps                = v_plan.max_reps,
         max_devices             = v_plan.max_devices,
         updated_at              = now()
   where id = v_pay.company_id
  returning jsonb_build_object(
              'subscription_status', subscription_status,
              'plan_id',             plan_id,
              'subscribed_until',    subscribed_until,
              'billing_cycle',       billing_cycle,
              'is_lifetime',         is_lifetime,
              'max_users',           max_users,
              'max_branches',        max_branches,
              'max_products',        max_products,
              'max_invoices_month',  max_invoices_month,
              'max_reps',            max_reps,
              'max_devices',         max_devices
            ) into v_after;
  update public.subscription_payments
     set applied_at  = now(),
         applied_by  = coalesce(auth.uid(), applied_by),
         verified_by = coalesce(verified_by, auth.uid()),
         verified_at = coalesce(verified_at, now())
   where id = p_payment_id
     and applied_at is null
  returning id into v_touched;
  if v_touched is null then
    return jsonb_build_object('ok', true, 'duplicate', true, 'payment_id', p_payment_id);
  end if;
  if p_source = 'admin' then
    perform public.admin_audit(
      'payment.apply', 'subscription_payment', p_payment_id,
      v_company.name || ' — ' || v_plan.label,
      p_reason, v_before, v_after,
      jsonb_build_object(
        'plan', v_plan.name,
        'plan_code', v_plan.code,
        'amount', v_pay.amount,
        'currency', v_pay.currency,
        'source', p_source
      )
    );
  end if;
  return jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'payment_id', p_payment_id,
    'company_id', v_pay.company_id,
    'subscribed_until', v_until,
    'is_lifetime', v_lifetime,
    'before', v_before,
    'after', v_after
  );
end;
$function$;
revoke all on function public.subscription_apply_core(uuid, text, text) from public, anon;
grant execute on function public.subscription_apply_core(uuid, text, text) to authenticated, service_role;

-- subscription_gateway_payment(text, text, uuid, numeric, text, jsonb)
CREATE OR REPLACE FUNCTION public.subscription_gateway_payment(p_gateway_id text, p_provider_txn_id text, p_payment_id uuid, p_amount numeric, p_currency text DEFAULT 'EGP'::text, p_payload jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_pay      public.subscription_payments;
  v_event_id uuid;
  v_result   jsonb;
  v_currency text := coalesce(nullif(btrim(p_currency), ''), 'EGP');
begin
  if not (coalesce(auth.role(), '') = 'service_role'
          or session_user in ('postgres', 'supabase_admin')) then
    raise exception 'gateway_caller_not_allowed' using errcode = '42501';
  end if;
  if coalesce(btrim(p_gateway_id), '') = ''
     or coalesce(btrim(p_provider_txn_id), '') = '' then
    raise exception 'gateway_event_missing_ids' using errcode = '22023';
  end if;
  insert into public.subscription_payment_events
    (gateway_id, provider_txn_id, payment_id, event_status, amount, currency, payload)
  values
    (btrim(p_gateway_id), btrim(p_provider_txn_id), p_payment_id, 'received',
     p_amount, v_currency, coalesce(p_payload, '{}'::jsonb))
  on conflict (gateway_id, provider_txn_id) do nothing
  returning id into v_event_id;
  if v_event_id is null then
    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'gateway_id', btrim(p_gateway_id),
      'provider_txn_id', btrim(p_provider_txn_id)
    );
  end if;
  select * into v_pay
    from public.subscription_payments
   where id = p_payment_id
     for update;
  if not found then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'payment_not_found'
     where id = v_event_id;
    return jsonb_build_object('ok', false, 'rejected', 'payment_not_found', 'payment_id', p_payment_id);
  end if;
  if p_amount is null or v_pay.amount is null or p_amount <> v_pay.amount then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'amount_mismatch'
     where id = v_event_id;
    return jsonb_build_object(
      'ok', false,
      'rejected', 'amount_mismatch',
      'expected_amount', v_pay.amount,
      'received_amount', p_amount
    );
  end if;
  if v_currency <> coalesce(v_pay.currency, 'EGP') then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'currency_mismatch'
     where id = v_event_id;
    return jsonb_build_object(
      'ok', false,
      'rejected', 'currency_mismatch',
      'expected_currency', coalesce(v_pay.currency, 'EGP'),
      'received_currency', v_currency
    );
  end if;
  update public.subscription_payments
     set status      = 'received',
         gateway_ref = btrim(p_provider_txn_id),
         verified_at = coalesce(verified_at, now())
   where id = p_payment_id;
  v_result := public.subscription_apply_core(
    p_payment_id, 'gateway',
    'تأكيد دفع من البوابة ' || btrim(p_gateway_id)
  );
  update public.subscription_payment_events
     set event_status = 'applied'
   where id = v_event_id;
  return v_result || jsonb_build_object(
    'gateway_id', btrim(p_gateway_id),
    'provider_txn_id', btrim(p_provider_txn_id)
  );
end;
$function$;
revoke all on function public.subscription_gateway_payment(text, text, uuid, numeric, text, jsonb) from public, anon;
grant execute on function public.subscription_gateway_payment(text, text, uuid, numeric, text, jsonb) to authenticated, service_role;

-- sync_tenant_to_jwt()
CREATE OR REPLACE FUNCTION public.sync_tenant_to_jwt()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    IF NEW.tenant_id IS NOT NULL THEN
        UPDATE auth.users
           SET raw_app_meta_data = COALESCE(raw_app_meta_data, '{}'::jsonb)
                                 || jsonb_build_object('tenant_id', NEW.tenant_id::text)
         WHERE id = NEW.id;
    END IF;
    RETURN NEW;
END;
$function$;
revoke all on function public.sync_tenant_to_jwt() from public, anon;
grant execute on function public.sync_tenant_to_jwt() to authenticated, service_role;

-- update_updated_at_column()
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    -- التحقق من وجود العمود updated_at في الجدول الحالي
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = TG_TABLE_NAME
        AND column_name = 'updated_at'
    ) THEN
        NEW.updated_at = NOW();
    END IF;
    RETURN NEW;
END;
$function$;
revoke all on function public.update_updated_at_column() from public, anon;
grant execute on function public.update_updated_at_column() to authenticated, service_role;

-- void_invoice_atomic(uuid)
CREATE OR REPLACE FUNCTION public.void_invoice_atomic(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_inv RECORD;
    v_item JSONB;
    v_sign INTEGER;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN
        RAISE EXCEPTION 'No tenant' USING errcode='P0001';
    END IF;

    IF NOT is_my_admin() THEN
        RAISE EXCEPTION 'Only admins can void invoices' USING errcode='P0003';
    END IF;

    IF p_invoice_id IS NULL THEN
        RAISE EXCEPTION 'invoice id required' USING errcode='P0004';
    END IF;

    SELECT * INTO v_inv FROM invoices
     WHERE id = p_invoice_id
       AND tenant_id = v_tenant
       AND deleted_at IS NULL
     FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice not found' USING errcode='P0001';
    END IF;

    IF v_inv.status = 'voided' THEN
        RETURN jsonb_build_object('success', true, 'id', p_invoice_id, 'deduplicated', true);
    END IF;

    IF v_inv.status = 'held' THEN
        UPDATE invoices
           SET status = 'voided',
               voided_at = NOW(),
               voided_by = auth.uid(),
               updated_at = NOW()
         WHERE id = p_invoice_id;
        RETURN jsonb_build_object('success', true, 'id', p_invoice_id, 'wasHeld', true);
    END IF;

    v_sign := CASE
        WHEN v_inv.type = 'sale'            THEN  1
        WHEN v_inv.type = 'purchase'        THEN -1
        WHEN v_inv.type = 'return_sale'     THEN -1
        WHEN v_inv.type = 'return_purchase' THEN  1
        ELSE 0
    END;

    IF v_sign <> 0 AND jsonb_typeof(v_inv.items) = 'array' THEN
        FOR v_item IN
            SELECT * FROM jsonb_array_elements(v_inv.items)
            ORDER BY COALESCE(value->>'productId', value->>'product_id')
        LOOP
            PERFORM apply_stock_delta(
                (COALESCE(v_item->>'productId', v_item->>'product_id'))::uuid,
                COALESCE(v_item->>'unitName', v_item->>'unit_name'),
                v_sign * (COALESCE((v_item->>'quantity')::numeric, 0)),
                'correction',
                p_invoice_id, 'invoice_void', 'فاتورة ملغاة',
                v_inv.device_id
            );
        END LOOP;
    END IF;

    IF v_inv.customer_id IS NOT NULL AND v_inv.type IN ('sale','return_sale') THEN
        IF v_inv.type = 'sale' THEN
            UPDATE parties
               SET balance = ROUND(balance + v_inv.remaining + v_inv.used_balance, 3),
                   updated_at = NOW()
             WHERE id = v_inv.customer_id AND tenant_id = v_tenant;
        ELSE
            UPDATE parties
               SET balance = ROUND(balance - v_inv.total, 3),
                   updated_at = NOW()
             WHERE id = v_inv.customer_id AND tenant_id = v_tenant;
        END IF;
    END IF;

    IF v_inv.supplier_id IS NOT NULL AND v_inv.type IN ('purchase','return_purchase') THEN
        IF v_inv.type = 'purchase' THEN
            UPDATE parties
               SET balance = ROUND(balance - (v_inv.total - v_inv.paid), 3),
                   updated_at = NOW()
             WHERE id = v_inv.supplier_id AND tenant_id = v_tenant;
        ELSE
            UPDATE parties
               SET balance = ROUND(balance + v_inv.total, 3),
                   updated_at = NOW()
             WHERE id = v_inv.supplier_id AND tenant_id = v_tenant;
        END IF;
    END IF;

    UPDATE invoices
       SET status = 'voided',
           voided_at = NOW(),
           voided_by = auth.uid(),
           updated_at = NOW()
     WHERE id = p_invoice_id;

    RETURN jsonb_build_object('success', true, 'id', p_invoice_id);
END;
$function$;
revoke all on function public.void_invoice_atomic(uuid) from public, anon;
grant execute on function public.void_invoice_atomic(uuid) to authenticated, service_role;

-- cash_ensure_account(uuid, text)
CREATE OR REPLACE FUNCTION public.cash_ensure_account(p_company_id uuid, p_type text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id   uuid;
  v_name text;
  v_try  text;
begin
  select a.id into v_id
    from public.cash_accounts a
   where a.company_id = p_company_id
     and a.type       = p_type
     and a.is_active
   order by a.created_at
   limit 1;

  if v_id is not null then
    return v_id;
  end if;

  if p_type is null or p_type = 'cash' then
    return null;
  end if;

  perform pg_advisory_xact_lock(hashtext(p_company_id::text || ':' || p_type));

  select a.id into v_id
    from public.cash_accounts a
   where a.company_id = p_company_id
     and a.type       = p_type
     and a.is_active
   order by a.created_at
   limit 1;

  if v_id is not null then
    return v_id;
  end if;

  -- مفيش حساب نشط بالنوع ده: نعمل واحد جديد. الحساب الموقوف مش بنلمسه،
  -- والاسم لازم يكون فريد لكل شركة فبنزوّد التاريخ لو الاسم محجوز.
  v_name := case p_type
              when 'card'     then 'حساب البطاقة'
              when 'bank'     then 'حساب البنك'
              when 'instapay' then 'حساب إنستاباي'
              else 'حساب ' || p_type
            end;
  v_try := v_name;

  if exists (
    select 1 from public.cash_accounts a
     where a.company_id = p_company_id and a.name = v_try
  ) then
    v_try := v_name || ' ' || to_char(now(), 'YYYYMMDD-HH24MISS');
  end if;

  insert into public.cash_accounts (company_id, name, type, is_active)
  values (p_company_id, v_try, p_type, true)
  returning id into v_id;

  return v_id;
end;
$function$;
revoke all on function public.cash_ensure_account(uuid, text) from public, anon;
grant execute on function public.cash_ensure_account(uuid, text) to authenticated, service_role;

-- get_database_usage()
CREATE OR REPLACE FUNCTION public.get_database_usage()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
  v_total_size text;
  v_total_bytes bigint;
  -- افتراضي: حد الخطة المجانية 500 ميجا. يمكنك تعديل هذا الرقم إذا رقيت لخطة Pro (8 جيجا = 8192)
  v_limit_mb int := 500; 
  v_limit_bytes bigint;
  v_usage_percent numeric;
BEGIN
  -- التحقق من صلاحية الأدمن
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE user_id = auth.uid() AND is_platform_admin = true) THEN
    RAISE EXCEPTION 'Access denied. Platform admin only.';
  END IF;

  -- جلب حجم قاعدة البيانات
  SELECT pg_size_pretty(pg_database_size(current_database())) INTO v_total_size;
  SELECT pg_database_size(current_database()) INTO v_total_bytes;
  
  v_limit_bytes := v_limit_mb * 1024 * 1024;
  v_usage_percent := (v_total_bytes::numeric / v_limit_bytes) * 100;

  RETURN json_build_object(
    'db_size_pretty', v_total_size,
    'db_size_bytes', v_total_bytes,
    'limit_mb', v_limit_mb,
    'usage_percent', round(v_usage_percent, 2)
  );
END;
$function$;
revoke all on function public.get_database_usage() from public, anon;
grant execute on function public.get_database_usage() to authenticated, service_role;

-- get_my_companies()
CREATE OR REPLACE FUNCTION public.get_my_companies()
 RETURNS SETOF companies
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.*
    from public.companies c
    join public.company_members m
      on m.company_id = c.id
   where m.user_id = auth.uid()
     and m.is_active
   order by c.name;
$function$;
revoke all on function public.get_my_companies() from public, anon;
grant execute on function public.get_my_companies() to authenticated, service_role;

-- get_platform_team()
CREATE OR REPLACE FUNCTION public.get_platform_team()
 RETURNS TABLE(user_id uuid, full_name text, email text, is_platform_admin boolean, is_platform_staff boolean, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_platform_admin() then
    raise exception 'Access denied: platform admin only';
  end if;

  return query
  select 
    p.user_id, 
    p.full_name, 
    u.email::text, 
    p.is_platform_admin, 
    p.is_platform_staff,
    p.created_at
  from public.profiles p
  join auth.users u on u.id = p.user_id
  where p.is_platform_admin = true OR p.is_platform_staff = true -- ✅ الفلتر هنا فقط
  order by p.created_at desc;
end;
$function$;
revoke all on function public.get_platform_team() from public, anon;
grant execute on function public.get_platform_team() to authenticated, service_role;

-- trigger_audit_companies()
CREATE OR REPLACE FUNCTION public.trigger_audit_companies()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF (TG_OP = 'UPDATE') THEN
        IF OLD.is_active IS DISTINCT FROM NEW.is_active THEN
            PERFORM public.log_audit_event(
                CASE WHEN NEW.is_active THEN 'تفعيل شركة' ELSE 'إيقاف شركة' END,
                'company', 
                NEW.id, 
                NEW.name, 
                NEW.suspension_reason, -- السبب
                jsonb_build_object('is_active', OLD.is_active),
                jsonb_build_object('is_active', NEW.is_active)
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$function$;
revoke all on function public.trigger_audit_companies() from public, anon;
grant execute on function public.trigger_audit_companies() to authenticated, service_role;

-- trigger_audit_profiles()
CREATE OR REPLACE FUNCTION public.trigger_audit_profiles()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF (TG_OP = 'UPDATE') THEN
        IF OLD.is_platform_admin IS DISTINCT FROM NEW.is_platform_admin THEN
            PERFORM public.log_audit_event(
                'تغيير صلاحية أدمن',
                'user', 
                NEW.user_id, 
                NEW.full_name,
                NULL,
                jsonb_build_object('is_platform_admin', OLD.is_platform_admin),
                jsonb_build_object('is_platform_admin', NEW.is_platform_admin)
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$function$;
revoke all on function public.trigger_audit_profiles() from public, anon;
grant execute on function public.trigger_audit_profiles() to authenticated, service_role;

-- get_my_tenant()
CREATE OR REPLACE FUNCTION public.get_my_tenant()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.get_my_tenant_id();
$function$;
revoke all on function public.get_my_tenant() from public, anon;
grant execute on function public.get_my_tenant() to authenticated, service_role;

do $$
declare
  v_missing text;
begin
  select string_agg(f, ', ') into v_missing from unnest(array['add_payment_atomic','app_plans_catalog','assign_sale_invoice_number','cash_ensure_account','company_limit_status','company_usage','create_employee_user','create_invoice_atomic','create_my_company','create_my_tenant','create_purchase_invoice','create_purchase_with_payment','current_user_is_admin','delete_tenant','get_all_tenants_data','get_customer_invoices','get_customer_unpaid_invoices','get_database_usage','get_my_companies','get_my_role','get_my_tenant','get_my_tenant_id','get_platform_team','get_pos_catalogue','get_pos_customers','get_returnable_sale_items','get_returnable_sales','get_super_admin_overview','get_user_tenant_id','guard_company_member_role','guard_role_change','is_admin','is_super_admin','next_invoice_number','next_sale_invoice_number','next_sale_return_number','next_sequence','pg_apply_template','push_dispatch_reconcile','register_device','register_device_token','rls_auto_enable','subscription_apply_core','subscription_gateway_payment','sync_tenant_to_jwt','trigger_audit_companies','trigger_audit_profiles','update_updated_at_column','void_invoice_atomic']) f
   where not exists (select 1 from pg_proc p
                        join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = f);
  if v_missing is not null then
    raise exception 'functions missing after migration: %', v_missing;
  end if;
  raise notice '49 function(s) in place';
end $$;

commit;
