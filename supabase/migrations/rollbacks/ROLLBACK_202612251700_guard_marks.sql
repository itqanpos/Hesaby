-- rollback لـ 202612251400_offline_ops_shift_id
--
-- بيرجّع كل الدوال لتعريفها الحي (اللي بيقرا إعدادات الجلسة) ويشيل الأعمدة
-- وجدول العلامات. تنبيه: الأعمدة بتتشال، فأي وردية اتسجلت على صفوف أوفلاين
-- بتضيع. نفّذه فقط لو الميجريشن نفسه اتسبب في مشكلة.
begin;

drop trigger if exists trg_cash_sale_payment_insert on public.sale_payments;
drop trigger if exists trg_cash_sale_confirm on public.sales;
drop trigger if exists trg_cash_expense_insert on public.expenses;
drop trigger if exists trg_cash_customer_payment_insert on public.customer_payments;

drop function if exists public.cash_record_sale_payment(uuid, uuid, uuid, numeric, text, uuid, uuid);
drop function if exists public.hesaby_guard_mark(text);
drop table if exists public.hesaby_guard_marks;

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

CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status text;
begin
  select status into v_status
    from public.sales
   where id = new.sale_id;

  -- A payment recorded on a draft waits for the confirmation. The trigger in
  -- section 4 records it then.
  if v_status is distinct from 'confirmed' then
    return new;
  end if;

  perform public.cash_record_sale_payment(
    new.company_id, new.sale_id, new.id, new.amount, new.payment_method,
    new.created_by
  );

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_cash_on_sale_confirm()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_leg  record;
  v_legs int := 0;
begin
  for v_leg in
    select id, company_id, sale_id, amount, payment_method, created_by
      from public.sale_payments
     where sale_id = new.id
     order by created_at, id
  loop
    perform public.cash_record_sale_payment(
      v_leg.company_id, v_leg.sale_id, v_leg.id, v_leg.amount,
      v_leg.payment_method, v_leg.created_by
    );
    v_legs := v_legs + 1;
  end loop;

  if v_legs = 0 and new.paid_amount > 0 then
    raise exception using
      errcode = 'P0001',
      message = 'SALE_PAYMENT_LEGS_MISSING',
      detail  = format('Sale %s has paid_amount %s and no sale_payments rows. Refusing to book it as cash.', new.id, new.paid_amount),
      hint    = 'اكتب أرجل الدفع على الفاتورة (طريقة ومبلغ كل دفعة) قبل التأكيد.';
  end if;

  return null;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_cash_from_expense()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type        text;
  v_account_id  uuid;
begin
  v_type := public.cash_method_to_account_type(new.payment_method);
  v_account_id := public.cash_default_account_id(new.company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  end if;
  if v_account_id is null then
    return new;
  end if;

  insert into public.cash_transactions (
    company_id, branch_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by
  ) values (
    new.company_id, new.branch_id, v_account_id, new.category_id,
    'out', new.amount,
    'expense', new.id,
    coalesce(new.reference, new.description),
    new.notes,
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_cash_from_customer_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_type        text;
  v_treasury_id uuid;
  v_account_id  uuid;
  v_category_id uuid;
begin
  -- تحصيل بواسطة مندوب عهدة: الحركة تروح على خزنة المندوب، مش الرئيسية.
  if new.sales_rep_id is not null then
    select treasury_id into v_treasury_id
      from public.sales_reps
     where id = new.sales_rep_id
       and rep_type = 'custody'
       and is_active = true;
  end if;

  v_type := public.cash_method_to_account_type(coalesce(new.method, 'cash'));
  v_account_id := public.cash_default_account_id(new.company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = v_type || '_account_missing',
      detail  = format(
        'الدفعة بطريقة %s محتاجة حساب خزنة من نوع %s، والشركة %s ماعندهاش حساب بالشكل ده.',
        coalesce(new.method, 'cash'), v_type, new.company_id
      ),
      hint    = 'شغّل ensure_cash_accounts للشركة، أو أضف حساب خزنة من النوع ده من شاشة الخزنة.';
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'دفعة عميل');

  insert into public.cash_transactions (
    company_id, account_id, treasury_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by, transaction_date
  ) values (
    new.company_id,
    v_account_id,
    v_treasury_id,
    v_category_id,
    'in',
    new.amount,
    'customer_payment',
    new.id,
    coalesce(new.reference, new.id::text),
    'تحصيل من عميل' ||
      case when v_treasury_id is not null then ' (عهدة مندوب)' else '' end,
    coalesce(new.created_by, auth.uid()),
    now()
  );

  return new;
end;
$function$;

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

CREATE OR REPLACE FUNCTION public.create_offline_expense(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_branch_id uuid;
  v_category_id uuid;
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

  -- ---- Insert ---------------------------------------------------------
  insert into public.expenses (
    company_id, branch_id, category_id, amount, expense_date,
    payment_method, notes, created_by, client_uuid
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
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.create_offline_customer_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_customer_id uuid;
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

  -- ---- Insert ---------------------------------------------------------
  insert into public.customer_payments (
    company_id, customer_id, amount, method, reference, notes,
    created_by, client_uuid
  )
  values (
    p_company_id,
    v_customer_id,
    v_amount,
    v_method,
    nullif(p_payload->>'reference', ''),
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.guard_demo_account()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if old.email = 'demo@hesaby.app'
     and new.encrypted_password is distinct from old.encrypted_password
     and coalesce(current_setting('hesaby.demo_seed', true), 'off') <> 'on'
  then
    raise exception 'حساب الديمو مشترك، ومينفعش تغيير كلمة مروره من التطبيق';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.sales_fill_rep_id()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.sales_rep_id is null
     and coalesce(current_setting('hesaby.rep_sale', true), 'off') = 'on' then
    new.sales_rep_id := public.current_sales_rep_id(new.company_id);
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.guard_purchases_paid_amount()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count int;
  v_sum   numeric(15,4);
begin
  -- إصلاح متعمَّد: الحارس بيقف لنفس الـtransaction بس.
  if coalesce(current_setting('hesaby.paid_amount_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- 1) المدفوع مقفول بعد ما الفاتورة تخرج من draft.
  if new.paid_amount is distinct from old.paid_amount
     and old.status <> 'draft' then
    raise exception using
      errcode = 'P0001',
      message = 'paid_amount_locked',
      detail  = format('Purchase %s is %s; paid_amount cannot change from %s to %s.',
                       old.id, old.status, old.paid_amount, new.paid_amount),
      hint    = 'سجّل دفعة مورد بدل ما تعدّل المبلغ.';
  end if;

  -- 2) التحقق عند التأكيد.
  if old.status = 'draft' and new.status = 'confirmed' then
    select count(*), coalesce(sum(sp.amount), 0)
      into v_count, v_sum
      from public.supplier_payments sp
     where sp.purchase_id = new.id;

    if v_count > 0 then
      if coalesce(new.paid_amount, 0) = 0 then
        raise exception using
          errcode = 'P0001',
          message = 'paid_amount_mismatch',
          detail  = format('Purchase %s has %s supplier payment(s) totalling %s but paid_amount is 0.',
                           new.id, v_count, v_sum),
          hint    = 'الفاتورة عليها دفعة مسجلة، المدفوع لازم يطابقها.';
      end if;

      if round(coalesce(new.paid_amount, 0), 4) <> round(v_sum, 4) then
        raise exception using
          errcode = 'P0001',
          message = 'paid_amount_mismatch',
          detail  = format('Purchase %s has supplier payments totalling %s but paid_amount is %s.',
                           new.id, v_sum, new.paid_amount),
          hint    = 'الفاتورة عليها دفعة مسجلة، المدفوع لازم يطابقها.';
      end if;
    end if;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.notify_send_push()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'net'
AS $function$
declare
  v_key  text;
  v_req  bigint;
  v_demo boolean := coalesce(current_setting('hesaby.demo_seed', true), '') = 'on';
begin
  -- (أ) بيانات الديمو: الإشعار نفسه بيتسجل عادي (عشان الشاشة تشتغل)،
  --     لكن مفيش إرسال. ده اللي كان بيعمل 34 نداء في ثانية.
  if v_demo then
    insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
    values (new.id, new.company_id, new.user_id, 'skipped', 'demo_seed');
    return new;
  end if;

  -- (ب) السر من الـvault. أي فشل هنا ما يوقفش الـinsert.
  begin
    select decrypted_secret
      into v_key
      from vault.decrypted_secrets
     where name = 'push_dispatch_secret'
     order by created_at desc
     limit 1;
  exception
    when others then
      v_key := null;
  end;

  if v_key is null or btrim(v_key) = '' or v_key like 'PUT_%' then
    insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
    values (new.id, new.company_id, new.user_id, 'skipped', 'no_secret');
    return new;
  end if;

  -- (ج) الإرسال نفسه. 30 ثانية بدل 5.
  begin
    v_req := net.http_post(
      url := 'https://emvqitmpdkkuyjzegyxf.supabase.co/functions/v1/send-push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || v_key
      ),
      body := jsonb_build_object(
        'type', 'INSERT',
        'table', 'notifications',
        'schema', 'public',
        'record', to_jsonb(new),
        'old_record', null
      ),
      timeout_milliseconds := 30000
    );

    insert into public.push_dispatch_log (notification_id, company_id, user_id, request_id, state)
    values (new.id, new.company_id, new.user_id, v_req, 'queued');
  exception
    when others then
      insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
      values (new.id, new.company_id, new.user_id, 'error', left(sqlerrm, 300));
  end;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public._seed_main_treasury(p_company_id uuid, p_amount numeric, p_notes text DEFAULT 'رصيد افتتاحي'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_main uuid;
  v_account uuid;
  v_ref uuid := gen_random_uuid();
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;

  v_main := public._custody_main_treasury(p_company_id);

  -- حساب الخزنة الرئيسية نفسها، مش «أول حساب نشط في الشركة»: الأول كان
  -- ممكن يقع على حساب عهدة مندوب لو اتخلق قبلها.
  select t.cash_account_id into v_account
    from public.treasuries t where t.id = v_main;
  if v_account is null then
    raise exception 'Main treasury % has no cash account', v_main;
  end if;

  -- The opening balance of the main treasury is seeded once in the life of a
  -- company, before any shift exists to hold it. The guard is stood down for
  -- this transaction only (is_local = true), which is the accountant's rule:
  -- the opening balance is allowed without a shift, everything after it is not.
  perform set_config('hesaby.cash_shift_guard', 'off', true);

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account, v_main, 'in', p_amount,
     'opening', v_ref::text, p_notes, auth.uid(), now());

  return jsonb_build_object('reference', v_ref, 'amount', p_amount,
                             'treasury_id', v_main);
end $function$;

CREATE OR REPLACE FUNCTION public.create_rep_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_rep_id uuid; v_rep_branch uuid; v_rep_active boolean; v_sale_id uuid; v_payload jsonb := p_payload;
begin
  select sr.id, sr.branch_id, sr.is_active into v_rep_id, v_rep_branch, v_rep_active
  from public.sales_reps sr where sr.company_id = p_company_id and sr.user_id = auth.uid() limit 1;

  if v_rep_id is null or v_rep_active is distinct from true then
    raise exception 'PERMISSION_DENIED: حساب مندوب غير صالح' using errcode = '42501';
  end if;

  if (v_payload->>'branch_id') is null or (v_payload->>'branch_id') = '' then
    v_payload := jsonb_set(v_payload, '{branch_id}', to_jsonb(v_rep_branch::text));
  end if;

  v_payload := jsonb_set(v_payload, '{sales_rep_id}', to_jsonb(v_rep_id::text));

  -- بيعة مندوب: التريجر aa_sales_fill_rep_id يكتب sales_rep_id، وحركة المخزون
  -- تروح مخزن العهدة.
  perform set_config('hesaby.rep_sale', 'on', true);

  v_sale_id := public.create_offline_sale(p_company_id, p_client_uuid, v_payload);

  update public.sales set sales_rep_id = v_rep_id where id = v_sale_id and sales_rep_id is null;
  return v_sale_id;
end $function$;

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
    alter table public.employee_salaries disable trigger trg_prevent_unpay_paid_salary;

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

  -- خزنة الفرع الرئيسي: عليها الحركة النقدية، ومنها بتتحمّل عهدة المندوب
  insert into public.treasuries (company_id, branch_id, name, kind, cash_account_id)
  select v_co, v_branch, 'خزنة الفرع الرئيسي', 'main', a.id
    from public.cash_accounts a
   where a.company_id = v_co and a.type = 'cash'
   limit 1
  returning id into v_treasury;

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
  perform set_config('hesaby.cash_shift_guard', 'off', true);

  -- رصيد افتتاحي للخزنة، عشان الدرج يبدأ موجب زي أي محل شغال
  insert into public.cash_transactions (
    company_id, branch_id, account_id, treasury_id, direction, amount,
    source_type, notes, recorded_by
  )
  select v_co, v_branch, a.id, v_treasury, 'in', 150000, 'opening',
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

  perform set_config('hesaby.cash_shift_guard', 'on', true);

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

create trigger trg_cash_sale_payment_insert
after insert on public.sale_payments
for each row
execute function public.trg_cash_from_sale_payment();

create trigger trg_cash_sale_confirm
after update on public.sales
for each row
when (old.status = 'draft' and new.status = 'confirmed')
execute function public.trg_cash_on_sale_confirm();

create trigger trg_cash_expense_insert
after insert on public.expenses
for each row
execute function public.trg_cash_from_expense();

create trigger trg_cash_customer_payment_insert
after insert on public.customer_payments
for each row
execute function public.trg_cash_from_customer_payment();

drop index if exists public.sale_payments_shift_id_idx;
drop index if exists public.expenses_shift_id_idx;
drop index if exists public.customer_payments_shift_id_idx;

alter table public.sale_payments     drop constraint if exists sale_payments_shift_id_fkey;
alter table public.expenses          drop constraint if exists expenses_shift_id_fkey;
alter table public.customer_payments drop constraint if exists customer_payments_shift_id_fkey;

alter table public.sale_payments     drop column if exists shift_id;
alter table public.expenses          drop column if exists shift_id;
alter table public.customer_payments drop column if exists shift_id;

commit;
