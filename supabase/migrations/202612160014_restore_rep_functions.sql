-- ============================================================================
-- 202612160014_restore_rep_functions.sql
--
-- بند (10) — تصدير دوال `public` الموجودة على الإنتاج ومش في `supabase/migrations`.
-- المجموعة: المندوبين والزيارات والعهدة
-- عدد الدوال: 31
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

-- _custody_main_treasury(uuid)
CREATE OR REPLACE FUNCTION public._custody_main_treasury(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_id uuid;
begin
  select id into v_id from treasuries where company_id = p_company_id and kind='main' limit 1;
  if v_id is null then raise exception 'No main treasury for company %', p_company_id; end if;
  return v_id;
end $function$;
revoke all on function public._custody_main_treasury(uuid) from public, anon;
grant execute on function public._custody_main_treasury(uuid) to authenticated, service_role;

-- add_rep_visit_plan(uuid, uuid, uuid, date)
CREATE OR REPLACE FUNCTION public.add_rep_visit_plan(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid, p_date date DEFAULT CURRENT_DATE)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_id    uuid;
  v_today date := coalesce(p_date, current_date);
begin
  if not exists (
    select 1 from public.sales_reps sr
     where sr.id = p_sales_rep_id
       and sr.company_id = p_company_id
       and sr.user_id = auth.uid()
       and sr.is_active = true
  ) then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  insert into public.rep_visit_plan
    (company_id, sales_rep_id, customer_id, plan_date, source, created_by)
  values
    (p_company_id, p_sales_rep_id, p_customer_id, v_today, 'rep', auth.uid())
  on conflict (company_id, sales_rep_id, customer_id, plan_date)
  do update set status = 'planned', source = 'rep', updated_at = now()
  returning id into v_id;

  return v_id;
end;
$function$;
revoke all on function public.add_rep_visit_plan(uuid, uuid, uuid, date) from public, anon;
grant execute on function public.add_rep_visit_plan(uuid, uuid, uuid, date) to authenticated, service_role;

-- attach_rep_visit_result(uuid, uuid, uuid)
CREATE OR REPLACE FUNCTION public.attach_rep_visit_result(p_visit_id uuid, p_sale_id uuid DEFAULT NULL::uuid, p_payment_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  update public.sales_rep_visits v
     set sale_id    = coalesce(p_sale_id, v.sale_id),
         payment_id = coalesce(p_payment_id, v.payment_id),
         updated_at = now()
   where v.id = p_visit_id
     and exists (
       select 1 from public.sales_reps sr
        where sr.id = v.sales_rep_id
          and sr.user_id = auth.uid()
     );
end;
$function$;
revoke all on function public.attach_rep_visit_result(uuid, uuid, uuid) from public, anon;
grant execute on function public.attach_rep_visit_result(uuid, uuid, uuid) to authenticated, service_role;

-- clear_rep_target(uuid, uuid, text, date)
CREATE OR REPLACE FUNCTION public.clear_rep_target(p_company_id uuid, p_sales_rep_id uuid, p_kind text, p_effective_from date DEFAULT NULL::date)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_from date := date_trunc('month', coalesce(p_effective_from, current_date))::date;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can clear a target'
      using errcode = '42501';
  end if;

  if v_from < date_trunc('month', current_date)::date then
    raise exception 'A closed month cannot be changed (% < %)', v_from, date_trunc('month', current_date)::date
      using errcode = '22023';
  end if;

  delete from public.rep_target_settings
  where company_id = p_company_id
    and sales_rep_id is not distinct from p_sales_rep_id
    and kind = p_kind
    and effective_from = v_from;

  return found;
end;
$function$;
revoke all on function public.clear_rep_target(uuid, uuid, text, date) from public, anon;
grant execute on function public.clear_rep_target(uuid, uuid, text, date) to authenticated, service_role;

-- create_rep_customer(uuid, text, text, text, uuid)
CREATE OR REPLACE FUNCTION public.create_rep_customer(p_company_id uuid, p_name text, p_phone text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_client_uuid uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
begin
  -- نفس فحص العضوية اللي الدوال التانية بتعمله: الغلاف security definer
  -- عشان يقدر يبص على الصف الموجود حتى لو RLS مخبية عن المستخدم، فمينفعش
  -- يبقى باب خلفي.
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_client_uuid is not null then
    select id into v_existing
    from public.customers
    where company_id = p_company_id
      and client_uuid = p_client_uuid
    limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    perform set_config('app.client_uuid', coalesce(p_client_uuid::text, ''), true);
    v_id := public.create_rep_customer_inner(
      p_company_id, p_name, p_phone, p_address
    );
    perform set_config('app.client_uuid', '', true);

    return v_id;
  exception
    -- طلبين بنفس المفتاح في نفس اللحظة: واحد فيهم كسب، والتاني بياخد صفه.
    when unique_violation then
      perform set_config('app.client_uuid', '', true);
      if p_client_uuid is null then
        raise;
      end if;
      select id into v_existing
      from public.customers
      where company_id = p_company_id
        and client_uuid = p_client_uuid
      limit 1;
      if v_existing is null then
        raise;
      end if;
      return v_existing;
  end;
end;
$function$;
revoke all on function public.create_rep_customer(uuid, text, text, text, uuid) from public, anon;
grant execute on function public.create_rep_customer(uuid, text, text, text, uuid) to authenticated, service_role;

-- create_rep_customer_inner(uuid, text, text, text)
CREATE OR REPLACE FUNCTION public.create_rep_customer_inner(p_company_id uuid, p_name text, p_phone text DEFAULT NULL::text, p_address text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_customer_id uuid;
begin
  -- 1. Security check
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- 2. Validate name
  if p_name is null or trim(p_name) = '' then
    raise exception 'Customer name cannot be empty' using errcode = '22023';
  end if;

  -- 3. Insert
  insert into public.customers (
    company_id, name, phone, address, balance, is_active, created_at, updated_at
  ) values (
    p_company_id, trim(p_name), nullif(trim(p_phone), ''), nullif(trim(p_address), ''), 0, true, now(), now()
  )
  returning id into v_customer_id;

  return v_customer_id;
end;
$function$;
revoke all on function public.create_rep_customer_inner(uuid, text, text, text) from public, anon;
grant execute on function public.create_rep_customer_inner(uuid, text, text, text) to authenticated, service_role;

-- create_rep_customer_payment(uuid, uuid, jsonb)
CREATE OR REPLACE FUNCTION public.create_rep_customer_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_sales_rep_id uuid;
  v_payment_id   uuid;
begin
  -- Resolve current user's active sales_rep in this company (if any)
  select sr.id into v_sales_rep_id
    from public.sales_reps sr
   where sr.company_id = p_company_id
     and sr.user_id    = auth.uid()
     and sr.is_active  = true
   limit 1;

  -- Delegate to the canonical function (all checks live there)
  v_payment_id := public.create_offline_customer_payment(
    p_company_id, p_client_uuid, p_payload
  );

  -- Tag with sales_rep_id (no-op if already tagged by a previous call)
  if v_sales_rep_id is not null then
    update public.customer_payments
       set sales_rep_id = v_sales_rep_id
     where id = v_payment_id
       and sales_rep_id is null;
  end if;

  return v_payment_id;
end;
$function$;
revoke all on function public.create_rep_customer_payment(uuid, uuid, jsonb) from public, anon;
grant execute on function public.create_rep_customer_payment(uuid, uuid, jsonb) to authenticated, service_role;

-- create_rep_sale_return(uuid, uuid, jsonb)
CREATE OR REPLACE FUNCTION public.create_rep_sale_return(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_sales_rep_id uuid;
  v_existing     uuid;
  v_return_id    uuid;
  v_sale_id      uuid;
  v_customer_id  uuid;
  v_refund       text;
  v_notes        text;
  v_branch_id    uuid;
  v_item         jsonb;
  v_status       text;
  v_items_count  int;
begin
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %', p_company_id
      using errcode = '42501';
  end if;

  if not public.has_permission(p_company_id, 'sales.create') then
    raise exception 'Permission denied: % lacks sales.create', auth.uid()
      using errcode = '42501';
  end if;

  select sr.id into v_sales_rep_id
    from public.sales_reps sr
   where sr.company_id = p_company_id
     and sr.user_id    = auth.uid()
     and sr.is_active  = true
   limit 1;

  if v_sales_rep_id is null then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  select id into v_existing
    from public.sale_returns
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;
  if v_existing is not null then
    return v_existing;
  end if;

  v_sale_id     := nullif(p_payload->>'sale_id', '')::uuid;
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  v_refund      := coalesce(p_payload->>'refund_method', 'credit_note');
  v_notes       := nullif(p_payload->>'notes', '');

  if v_refund not in ('credit_note', 'cash') then
    raise exception 'Invalid refund_method: %', v_refund
      using errcode = '22023';
  end if;

  if v_sale_id is not null then
    select s.branch_id, s.customer_id
      into v_branch_id, v_customer_id
      from public.sales s
     where s.id = v_sale_id
       and s.company_id = p_company_id;
    if v_branch_id is null then
      raise exception 'Sale % not found in company %', v_sale_id, p_company_id
        using errcode = '23503';
    end if;
  else
    select sr.branch_id into v_branch_id
      from public.sales_reps sr
     where sr.id = v_sales_rep_id;
    if v_branch_id is null then
      raise exception 'Rep has no branch assigned'
        using errcode = '23503';
    end if;
  end if;

  if v_refund = 'credit_note' and v_customer_id is null then
    raise exception 'credit_note refund requires a customer'
      using errcode = '23514';
  end if;

  select jsonb_array_length(coalesce(p_payload->'items', '[]'::jsonb))
    into v_items_count;
  if v_items_count = 0 then
    raise exception 'Return must contain at least one item'
      using errcode = '22023';
  end if;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, customer_id,
    status, refund_method, notes,
    created_by, sales_rep_id, client_uuid
  ) values (
    p_company_id, v_branch_id, v_sale_id, v_customer_id,
    'draft', v_refund, v_notes,
    auth.uid(), v_sales_rep_id, p_client_uuid
  )
  returning id into v_return_id;

  for v_item in select * from jsonb_array_elements(p_payload->'items')
  loop
    insert into public.sale_return_items (
      company_id, return_id,
      sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total,
      notes
    ) values (
      p_company_id, v_return_id,
      nullif(v_item->>'sale_item_id', '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_price')::numeric,
      (v_item->>'quantity')::numeric * (v_item->>'unit_price')::numeric,
      nullif(v_item->>'notes', '')
    );
  end loop;

  update public.sale_returns
     set status = 'confirmed'
   where id = v_return_id;

  select status into v_status
    from public.sale_returns
   where id = v_return_id;
  if v_status != 'confirmed' then
    raise exception 'Failed to confirm return % (status: %)', v_return_id, v_status
      using errcode = '23514';
  end if;

  return v_return_id;
end;
$function$;
revoke all on function public.create_rep_sale_return(uuid, uuid, jsonb) from public, anon;
grant execute on function public.create_rep_sale_return(uuid, uuid, jsonb) to authenticated, service_role;

-- create_rep_sale_return_v2(uuid, uuid, jsonb)
CREATE OR REPLACE FUNCTION public.create_rep_sale_return_v2(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing_id  uuid;
  v_return_id    uuid;
  v_customer_id  uuid;
  v_refund       text;
  v_total        numeric;
  v_old_balance  numeric;
  v_new_balance  numeric;
begin
  -- ── 0) Idempotency: لو الـ uuid مستخدم، ارجع فورًا بلا تصحيح ──
  select id into v_existing_id
    from public.sale_returns
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing_id is not null then
    return v_existing_id;
  end if;

  -- ── 1) صلاحيات (نفس منطق create_rep_sale_return) ──
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %', p_company_id
      using errcode = '42501';
  end if;

  if not public.has_permission(p_company_id, 'sales.create') then
    raise exception 'Permission denied: % lacks sales.create', auth.uid()
      using errcode = '42501';
  end if;

  -- ── 2) اقرأ البيانات المطلوبة من الـ payload ──
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  v_refund      := coalesce(p_payload->>'refund_method', 'credit_note');

  -- ── 3) اقرأ الرصيد القديم (فقط credit_note + عميل) ──
  if v_refund = 'credit_note' and v_customer_id is not null then
    select balance into v_old_balance
      from public.customers
     where id = v_customer_id
       and company_id = p_company_id;

    if v_old_balance is null then
      raise exception 'Customer % not found in company %', v_customer_id, p_company_id
        using errcode = '23503';
    end if;
  end if;

  -- ── 4) استدعِ الدالة القديمة كما هي ──
  v_return_id := public.create_rep_sale_return(
    p_company_id  => p_company_id,
    p_client_uuid => p_client_uuid,
    p_payload     => p_payload
  );

  -- ── 5) اقرأ الإجمالي الفعلي بعد الـ triggers ──
  select total into v_total
    from public.sale_returns
   where id = v_return_id
     and company_id = p_company_id;

  -- ── 6) تصحيح جراحي للرصيد لو الـ trigger قيّده ──
  if v_refund = 'credit_note'
     and v_customer_id is not null
     and v_total is not null
     and v_total > 0 then
    v_new_balance := v_old_balance - v_total;

    if v_new_balance < 0 then
      -- الشرط balance > v_new_balance: لا يرفع رصيدًا أبدًا
      update public.customers
         set balance = v_new_balance
       where id = v_customer_id
         and company_id = p_company_id
         and balance > v_new_balance;
    end if;
  end if;

  return v_return_id;
end;
$function$;
revoke all on function public.create_rep_sale_return_v2(uuid, uuid, jsonb) from public, anon;
grant execute on function public.create_rep_sale_return_v2(uuid, uuid, jsonb) to authenticated, service_role;

-- create_rep_visit(uuid, uuid, uuid, text, text, numeric, numeric, uuid)
CREATE OR REPLACE FUNCTION public.create_rep_visit(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid DEFAULT NULL::uuid, p_purpose text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric, p_client_uuid uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
begin
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_client_uuid is not null then
    select id into v_existing
    from public.sales_rep_visits
    where company_id = p_company_id
      and client_uuid = p_client_uuid
    limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    perform set_config('app.client_uuid', coalesce(p_client_uuid::text, ''), true);
    v_id := public.create_rep_visit_inner(
      p_company_id, p_sales_rep_id, p_customer_id, p_purpose, p_notes,
      p_latitude, p_longitude
    );
    perform set_config('app.client_uuid', '', true);

    return v_id;
  exception
    when unique_violation then
      perform set_config('app.client_uuid', '', true);
      if p_client_uuid is null then
        raise;
      end if;
      select id into v_existing
      from public.sales_rep_visits
      where company_id = p_company_id
        and client_uuid = p_client_uuid
      limit 1;
      if v_existing is null then
        raise;
      end if;
      return v_existing;
  end;
end;
$function$;
revoke all on function public.create_rep_visit(uuid, uuid, uuid, text, text, numeric, numeric, uuid) from public, anon;
grant execute on function public.create_rep_visit(uuid, uuid, uuid, text, text, numeric, numeric, uuid) to authenticated, service_role;

-- create_rep_visit_inner(uuid, uuid, uuid, text, text, numeric, numeric)
CREATE OR REPLACE FUNCTION public.create_rep_visit_inner(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid, p_purpose text, p_notes text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_id uuid;
begin
  if not exists (
    select 1 from public.sales_reps sr
     where sr.id        = p_sales_rep_id
       and sr.company_id = p_company_id
       and sr.user_id   = auth.uid()
       and sr.is_active = true
  ) then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  insert into public.sales_rep_visits (
    company_id, sales_rep_id, customer_id,
    purpose, notes, latitude, longitude
  ) values (
    p_company_id, p_sales_rep_id, p_customer_id,
    p_purpose, p_notes, p_latitude, p_longitude
  )
  returning id into v_id;

  return v_id;
end;
$function$;
revoke all on function public.create_rep_visit_inner(uuid, uuid, uuid, text, text, numeric, numeric) from public, anon;
grant execute on function public.create_rep_visit_inner(uuid, uuid, uuid, text, text, numeric, numeric) to authenticated, service_role;

-- create_rep_visit_v2(uuid, uuid, uuid, text, text, numeric, numeric, uuid, text, uuid, uuid, uuid)
CREATE OR REPLACE FUNCTION public.create_rep_visit_v2(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid DEFAULT NULL::uuid, p_purpose text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric, p_client_uuid uuid DEFAULT NULL::uuid, p_outcome text DEFAULT NULL::text, p_plan_id uuid DEFAULT NULL::uuid, p_sale_id uuid DEFAULT NULL::uuid, p_payment_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id       uuid;
begin
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id = auth.uid()
       and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.sales_reps sr
     where sr.id = p_sales_rep_id
       and sr.company_id = p_company_id
       and sr.user_id = auth.uid()
       and sr.is_active = true
  ) then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  -- نفس عملية الأوفلاين مرتين = صف واحد.
  if p_client_uuid is not null then
    select v.id into v_existing
      from public.sales_rep_visits v
     where v.company_id = p_company_id
       and v.client_uuid = p_client_uuid
     limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  insert into public.sales_rep_visits (
    company_id, sales_rep_id, customer_id, purpose, notes,
    latitude, longitude, client_uuid, outcome, plan_id, sale_id, payment_id
  ) values (
    p_company_id, p_sales_rep_id, p_customer_id, coalesce(p_purpose, 'general'),
    p_notes, p_latitude, p_longitude, p_client_uuid, p_outcome, p_plan_id,
    p_sale_id, p_payment_id
  )
  returning id into v_id;

  -- أول زيارة للعميل بتثبت إحداثياته، فالخطة تترتب بالأقرب من تاني يوم.
  if p_customer_id is not null
     and p_latitude is not null
     and p_longitude is not null then
    update public.customers c
       set latitude  = p_latitude,
           longitude = p_longitude
     where c.id = p_customer_id
       and c.company_id = p_company_id
       and (c.latitude is null or c.longitude is null);
  end if;

  -- الخطة بتتقفل: بالمعرّف لو اتبعت، أو بنفس العميل النهاردة.
  update public.rep_visit_plan pl
     set status = 'done',
         updated_at = now()
   where pl.company_id = p_company_id
     and pl.sales_rep_id = p_sales_rep_id
     and pl.status = 'planned'
     and (
       (p_plan_id is not null and pl.id = p_plan_id)
       or (
         p_customer_id is not null
         and pl.customer_id = p_customer_id
         and pl.plan_date = current_date
       )
     );

  return v_id;
end;
$function$;
revoke all on function public.create_rep_visit_v2(uuid, uuid, uuid, text, text, numeric, numeric, uuid, text, uuid, uuid, uuid) from public, anon;
grant execute on function public.create_rep_visit_v2(uuid, uuid, uuid, text, text, numeric, numeric, uuid, text, uuid, uuid, uuid) to authenticated, service_role;

-- current_sales_rep_id(uuid)
CREATE OR REPLACE FUNCTION public.current_sales_rep_id(p_company_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select id from public.sales_reps
  where company_id = p_company_id
    and user_id = auth.uid()
    and is_active = true
  limit 1;
$function$;
revoke all on function public.current_sales_rep_id(uuid) from public, anon;
grant execute on function public.current_sales_rep_id(uuid) to authenticated, service_role;

-- custody_transfer_cash(uuid, uuid, text, numeric, text)
CREATE OR REPLACE FUNCTION public.custody_transfer_cash(p_company_id uuid, p_rep_id uuid, p_direction text, p_amount numeric, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_treasury uuid;
  v_main_treasury uuid;
  v_from uuid; v_to uuid;
  v_ref uuid := gen_random_uuid();
  v_account_from uuid;
  v_account_to   uuid;
  v_from_bal numeric;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;
  if p_direction not in ('assign','return') then
    raise exception 'Invalid direction: %', p_direction;
  end if;

  select treasury_id into v_rep_treasury
  from sales_reps
  where id = p_rep_id and company_id = p_company_id;
  if v_rep_treasury is null then
    raise exception 'Rep % has no custody treasury', p_rep_id;
  end if;

  v_main_treasury := public._custody_main_treasury(p_company_id);

  if p_direction = 'assign' then
    v_from := v_main_treasury; v_to := v_rep_treasury;
  else
    v_from := v_rep_treasury; v_to := v_main_treasury;
  end if;

  -- ⚠️ NEW: balance check for BOTH directions
  select coalesce(balance,0) into v_from_bal
  from treasury_balances where treasury_id = v_from;

  if v_from_bal < p_amount then
    raise exception 'Insufficient source treasury balance: available % < requested %',
      v_from_bal, p_amount;
  end if;

  -- كل رجل بتاخد حساب خزنتها. قبل كده الاتنين كانوا بياخدوا أول حساب نقدي
  -- في الشركة، فالفلوس كانت بتتحرك في الخزنة وتفضل في حساب الفرع.
  select t.cash_account_id into v_account_from
    from public.treasuries t where t.id = v_from;
  select t.cash_account_id into v_account_to
    from public.treasuries t where t.id = v_to;

  if v_account_from is null or v_account_to is null then
    raise exception 'Treasury % or % has no cash account', v_from, v_to;
  end if;

  -- The drawer legs of a custody transfer are ordinary cash movements: they
  -- need an open shift for whoever records them, and the guard says so. The
  -- refusal is re-worded here so the app shows a message about the transfer.
  begin
  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account_from, v_from, 'out', p_amount,
     'custody_transfer_out', v_ref::text, p_notes, auth.uid(), now());

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account_to, v_to, 'in', p_amount,
     'custody_transfer_in', v_ref::text, p_notes, auth.uid(), now());
  exception when others then
    if sqlerrm in ('shift_required', 'shift_previous_day_open') then
      raise exception using
        errcode = 'P0001',
        message = sqlerrm,
        detail  = 'A custody cash transfer was refused because the person recording it has no open shift for today.',
        hint    = case when sqlerrm = 'shift_required'
                       then 'افتح وردية أولًا، ثم أعد تحويل العهدة.'
                       else 'اقفل وردية اليوم السابق أولًا، ثم أعد تحويل العهدة.'
                  end;
    end if;
    raise;
  end;

  return jsonb_build_object(
    'reference', v_ref,
    'direction', p_direction,
    'from_treasury', v_from,
    'to_treasury', v_to,
    'amount', p_amount
  );
end $function$;
revoke all on function public.custody_transfer_cash(uuid, uuid, text, numeric, text) from public, anon;
grant execute on function public.custody_transfer_cash(uuid, uuid, text, numeric, text) to authenticated, service_role;

-- get_rep_custody_dashboard(uuid)
CREATE OR REPLACE FUNCTION public.get_rep_custody_dashboard(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_id uuid;
begin
  select id into v_rep_id
  from sales_reps
  where user_id = auth.uid()
    and company_id = p_company_id
    and is_active = true;
  if v_rep_id is null then
    raise exception 'Not an active rep in this company';
  end if;

  return (
    select to_jsonb(s)
    from rep_custody_summary s
    where s.sales_rep_id = v_rep_id
  );
end $function$;
revoke all on function public.get_rep_custody_dashboard(uuid) from public, anon;
grant execute on function public.get_rep_custody_dashboard(uuid) to authenticated, service_role;

-- get_rep_custody_ledger_cash(uuid, zone, zone)
CREATE OR REPLACE FUNCTION public.get_rep_custody_ledger_cash(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(id uuid, transaction_date timestamp with time zone, direction text, amount numeric, source_type text, reference text, notes text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_t uuid;
begin
  -- إصلاح: استخدام sr.id
  select sr.treasury_id into v_t from sales_reps sr
  where sr.user_id = auth.uid() and sr.company_id = p_company_id and sr.is_active = true;
  
  if v_t is null then raise exception 'No active custody treasury'; end if;
  
  return query select ct.id, ct.transaction_date, ct.direction, ct.amount,
    ct.source_type, ct.reference, ct.notes
    from cash_transactions ct
    where ct.treasury_id = v_t
      and (p_from is null or ct.transaction_date >= p_from)
      and (p_to is null or ct.transaction_date <= p_to)
    order by ct.transaction_date desc;
end $function$;
revoke all on function public.get_rep_custody_ledger_cash(uuid, zone, zone) from public, anon;
grant execute on function public.get_rep_custody_ledger_cash(uuid, zone, zone) to authenticated, service_role;

-- get_rep_dashboard(uuid, uuid)
CREATE OR REPLACE FUNCTION public.get_rep_dashboard(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  return (
    with
      v_today as (select date_trunc('day',   now()) as ts),
      v_month as (select date_trunc('month', now()) as ts)
    select jsonb_build_object(
      'today_sales', coalesce((
        select sum(total) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_today)
      ), 0),
      'today_invoices', coalesce((
        select count(*) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_today)
      ), 0),
      'today_collections', coalesce((
        select sum(amount) from public.customer_payments
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and created_at  >= (select ts from v_today)
      ), 0),
      'month_sales', coalesce((
        select sum(total) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_month)
      ), 0),
      'customers_count', coalesce((
        select count(*) from public.customers
        where company_id = p_company_id
      ), 0),
      'monthly_target', coalesce((
        select r.target
        from public.sales_reps sr
        join public.reps r on r.id = sr.rep_id
        where sr.id = p_sales_rep_id
        limit 1
      ), 0),
      'recent_sales', coalesce((
        select jsonb_agg(row_to_json(x)) from (
          select invoice_number as title, total as amount, sale_date as date
          from public.sales
          where company_id   = p_company_id
            and sales_rep_id = p_sales_rep_id
            and status      <> 'cancelled'
          order by sale_date desc limit 3
        ) x
      ), '[]'::jsonb),
      'recent_payments', coalesce((
        select jsonb_agg(row_to_json(x)) from (
          select amount, created_at as date
          from public.customer_payments
          where company_id   = p_company_id
            and sales_rep_id = p_sales_rep_id
          order by created_at desc limit 3
        ) x
      ), '[]'::jsonb)
    )
  );
end;
$function$;
revoke all on function public.get_rep_dashboard(uuid, uuid) from public, anon;
grant execute on function public.get_rep_dashboard(uuid, uuid) to authenticated, service_role;

-- get_rep_own_stock(uuid)
CREATE OR REPLACE FUNCTION public.get_rep_own_stock(p_company_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_wh uuid;
begin
  select warehouse_id into v_wh
  from public.sales_reps
  where user_id = auth.uid()
    and company_id = p_company_id
    and is_active = true;

  if v_wh is null then
    return;
  end if;

  return query
    select p.id, p.name, p.sku,
           u.name,
           wb.quantity_on_hand
    from public.warehouse_balances wb
    join public.products p
      on p.id = wb.product_id and p.company_id = p_company_id
    left join public.units u on u.id = p.default_unit_id
    where wb.warehouse_id = v_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end $function$;
revoke all on function public.get_rep_own_stock(uuid) from public, anon;
grant execute on function public.get_rep_own_stock(uuid) to authenticated, service_role;

-- get_rep_returns(uuid, uuid, date, date)
CREATE OR REPLACE FUNCTION public.get_rep_returns(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, return_number text, return_date timestamp with time zone, total numeric, status text, refund_method text, customer_id uuid, customer_name text, sale_id uuid, invoice_number text, notes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  return query
    select
      sr.id, sr.return_number, sr.return_date::timestamptz, sr.total,
      sr.status, sr.refund_method, sr.customer_id,
      c.name as customer_name, sr.sale_id, s.invoice_number, sr.notes
    from public.sale_returns sr
    left join public.customers c
      on c.id = sr.customer_id and c.company_id = sr.company_id
    left join public.sales s
      on s.id = sr.sale_id and s.company_id = sr.company_id
    where sr.company_id    = p_company_id
      and sr.sales_rep_id  = p_sales_rep_id
      and (p_from_date is null or sr.return_date >= p_from_date)
      and (p_to_date   is null or sr.return_date <= p_to_date)
    order by sr.return_date desc, sr.created_at desc;
end;
$function$;
revoke all on function public.get_rep_returns(uuid, uuid, date, date) from public, anon;
grant execute on function public.get_rep_returns(uuid, uuid, date, date) to authenticated, service_role;

-- get_rep_stock_requests(uuid)
CREATE OR REPLACE FUNCTION public.get_rep_stock_requests(p_company_id uuid)
 RETURNS TABLE(id uuid, items jsonb, status text, admin_notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_rep_id uuid;
begin
  select sr.id into v_rep_id from public.sales_reps sr
  where sr.user_id = auth.uid() and sr.company_id = p_company_id and sr.is_active = true;
  if v_rep_id is null then raise exception 'Not an active rep'; end if;

  return query
    select r.id,
      (select jsonb_agg(jsonb_build_object(
          'product_id', p.id, 'product_name', p.name,
          'quantity', (i->>'quantity')::numeric))
       from jsonb_array_elements(r.items) i
       join public.products p on p.id = (i->>'product_id')::uuid) as items_list,
      r.status, r.admin_notes, r.created_at
    from public.custody_stock_requests r
    where r.sales_rep_id = v_rep_id
    order by r.created_at desc;
end $function$;
revoke all on function public.get_rep_stock_requests(uuid) from public, anon;
grant execute on function public.get_rep_stock_requests(uuid) to authenticated, service_role;

-- get_rep_targets_commissions(uuid, uuid)
CREATE OR REPLACE FUNCTION public.get_rep_targets_commissions(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_base    jsonb;
  v_rep_id  uuid;
  v_month   date := date_trunc('month', current_date)::date;
  v_target  numeric;
  v_rate    numeric;
  v_history jsonb;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_base := public.get_rep_targets_commissions_base(p_company_id, p_sales_rep_id);

  select rep_id into v_rep_id
  from public.sales_reps
  where id = p_sales_rep_id and company_id = p_company_id;

  v_target := coalesce(
    public.rep_target_value(
      p_company_id, p_sales_rep_id, v_rep_id, 'monthly_target', v_month),
    (v_base->>'target')::numeric,
    0);
  v_rate := coalesce(
    public.rep_target_value(
      p_company_id, p_sales_rep_id, v_rep_id, 'net_sales_commission', v_month),
    (v_base->>'commission_rate')::numeric,
    0);

  -- كل شهر في السجل بياخد هدفه ونسبته هو، مش هدف النهاردة
  select coalesce(
           jsonb_agg(
             elem || jsonb_build_object(
               'target', coalesce(
                 public.rep_target_value(
                   p_company_id, p_sales_rep_id, v_rep_id, 'monthly_target',
                   ((elem->>'month') || '-01')::date),
                 (v_base->>'target')::numeric, 0),
               'commission_rate', coalesce(
                 public.rep_target_value(
                   p_company_id, p_sales_rep_id, v_rep_id,
                   'net_sales_commission',
                   ((elem->>'month') || '-01')::date),
                 (v_base->>'commission_rate')::numeric, 0),
               'commission_due', round(
                 coalesce((elem->>'net_sales')::numeric, 0)
                 * coalesce(
                     public.rep_target_value(
                       p_company_id, p_sales_rep_id, v_rep_id,
                       'net_sales_commission',
                       ((elem->>'month') || '-01')::date),
                     (v_base->>'commission_rate')::numeric, 0)
                 / 100.0, 2)
             )
             order by (elem->>'month') desc
           ),
           '[]'::jsonb
         )
    into v_history
  from jsonb_array_elements(
         coalesce(v_base->'monthly_history', '[]'::jsonb)
       ) as elem;

  return v_base || jsonb_build_object(
    'target',          v_target,
    'commission_rate', v_rate,
    'monthly_history', v_history
  );
end;
$function$;
revoke all on function public.get_rep_targets_commissions(uuid, uuid) from public, anon;
grant execute on function public.get_rep_targets_commissions(uuid, uuid) to authenticated, service_role;

-- get_rep_targets_commissions_base(uuid, uuid)
CREATE OR REPLACE FUNCTION public.get_rep_targets_commissions_base(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  return (
    with
      v_period as (
        select
          date_trunc('month', now())::date as month_start,
          (date_trunc('month', now()) + interval '1 month - 1 day')::date as month_end,
          now()::date as today
      ),
      v_rep as (
        select
          sr.id as sales_rep_id,
          coalesce(r.target, 0) as target,
          coalesce(r.commission, 0) as commission_rate
        from public.sales_reps sr
        left join public.reps r on r.id = sr.rep_id
        where sr.id = p_sales_rep_id
          and sr.company_id = p_company_id
        limit 1
      ),
      v_sales as (
        select date_trunc('month', sale_date)::date as month,
               sum(total) as gross_sales, count(*) as invoices
        from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= date_trunc('month', now()) - interval '5 months'
        group by date_trunc('month', sale_date)::date
      ),
      v_returns as (
        select date_trunc('month', return_date)::date as month,
               sum(total) as returns
        from public.sale_returns
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status       = 'confirmed'
          and return_date >= date_trunc('month', now()) - interval '5 months'
        group by date_trunc('month', return_date)::date
      ),
      v_monthly as (
        select
          coalesce(s.month, r.month) as month,
          coalesce(s.gross_sales, 0) as gross_sales,
          coalesce(r.returns, 0) as returns,
          coalesce(s.invoices, 0) as invoices,
          (coalesce(s.gross_sales, 0) - coalesce(r.returns, 0)) as net_sales
        from v_sales s
        full outer join v_returns r on r.month = s.month
      )
    select jsonb_build_object(
      'target',            coalesce((select target          from v_rep), 0),
      'commission_rate',   coalesce((select commission_rate from v_rep), 0),
      'current_month',     (select to_char(month_start, 'YYYY-MM') from v_period),
      'current_gross_sales', coalesce((
        select gross_sales from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_returns', coalesce((
        select returns from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_net_sales', coalesce((
        select net_sales from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_invoices', coalesce((
        select invoices from v_monthly where month = (select month_start from v_period)
      ), 0),
      'days_in_month',     (select extract(day from month_end)::int from v_period),
      'days_elapsed',      (select extract(day from today)::int from v_period),
      'monthly_history', coalesce((
        select jsonb_agg(row_to_json(m) order by m.month desc) from (
          select to_char(month, 'YYYY-MM') as month,
                 gross_sales, returns, net_sales, invoices
          from v_monthly order by month desc limit 6
        ) m
      ), '[]'::jsonb)
    )
  );
end;
$function$;
revoke all on function public.get_rep_targets_commissions_base(uuid, uuid) from public, anon;
grant execute on function public.get_rep_targets_commissions_base(uuid, uuid) to authenticated, service_role;

-- get_rep_visit_followups(uuid, uuid, integer)
CREATE OR REPLACE FUNCTION public.get_rep_visit_followups(p_company_id uuid, p_sales_rep_id uuid, p_days integer DEFAULT 7)
 RETURNS TABLE(kind text, customer_id uuid, customer_name text, phone text, balance numeric, last_visit_at timestamp with time zone, last_outcome text, plan_id uuid, plan_date date)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_days integer := greatest(1, coalesce(p_days, 7));
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
  -- (أ) محتاجين زيارة: عليه رصيد أو ما اتزارش من المدة، ولسه مش في خطة النهاردة
  select 'due'::text,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         null::uuid,
         null::date
    from public.customers c
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = c.company_id
         and v.sales_rep_id = p_sales_rep_id
         and v.customer_id = c.id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where c.company_id = p_company_id
     and c.is_active = true
     and (
       coalesce(c.balance, 0) > 0
       or lv.last_visit_at is null
       or lv.last_visit_at < now() - make_interval(days => v_days)
     )
     and not exists (
       select 1 from public.sales_rep_visits vt
        where vt.company_id = c.company_id
          and vt.sales_rep_id = p_sales_rep_id
          and vt.customer_id = c.id
          and vt.visit_date::date = current_date
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = p_sales_rep_id
          and pl.customer_id = c.id
          and pl.plan_date = current_date
          and pl.status = 'planned'
     )
   order by coalesce(c.balance, 0) desc, lv.last_visit_at nulls first
   limit 30;

  return query
  -- (ب) زيارات مخططة ما تمتش (آخر 14 يوم)
  select 'missed'::text,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         lv.last_outcome,
         pl.id,
         pl.plan_date
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    left join lateral (
      select v.visit_date as last_visit_at, v.outcome as last_outcome
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
       order by v.visit_date desc
       limit 1
    ) lv on true
   where pl.company_id = p_company_id
     and pl.sales_rep_id = p_sales_rep_id
     and pl.status = 'planned'
     and pl.plan_date < current_date
     and pl.plan_date >= current_date - 14
   order by pl.plan_date desc;
end;
$function$;
revoke all on function public.get_rep_visit_followups(uuid, uuid, integer) from public, anon;
grant execute on function public.get_rep_visit_followups(uuid, uuid, integer) to authenticated, service_role;

-- get_rep_visit_plan(uuid, uuid, date, numeric, numeric)
CREATE OR REPLACE FUNCTION public.get_rep_visit_plan(p_company_id uuid, p_sales_rep_id uuid, p_date date DEFAULT CURRENT_DATE, p_lat numeric DEFAULT NULL::numeric, p_lng numeric DEFAULT NULL::numeric)
 RETURNS TABLE(plan_id uuid, customer_id uuid, customer_name text, phone text, balance numeric, last_visit_at timestamp with time zone, distance_km numeric, source text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_today date := coalesce(p_date, current_date);
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- التوليد التلقائي: 20 عميل كحد أقصى في اليوم، الأهم أولًا.
  insert into public.rep_visit_plan
    (company_id, sales_rep_id, customer_id, plan_date, source)
  select p_company_id, p_sales_rep_id, c.id, v_today, 'auto'
    from public.customers c
   where c.company_id = p_company_id
     and c.is_active = true
     and (
       coalesce(c.balance, 0) > 0
       or not exists (
         select 1 from public.sales_rep_visits v
          where v.company_id = c.company_id
            and v.sales_rep_id = p_sales_rep_id
            and v.customer_id = c.id
            and v.visit_date >= v_today - interval '7 days'
       )
     )
     and not exists (
       select 1 from public.sales_rep_visits v2
        where v2.company_id = c.company_id
          and v2.sales_rep_id = p_sales_rep_id
          and v2.customer_id = c.id
          and v2.visit_date::date = v_today
     )
     and not exists (
       select 1 from public.rep_visit_plan pl
        where pl.company_id = p_company_id
          and pl.sales_rep_id = p_sales_rep_id
          and pl.customer_id = c.id
          and pl.plan_date = v_today
     )
   order by coalesce(c.balance, 0) desc, c.name
   limit 20
  on conflict do nothing;

  return query
  select pl.id,
         c.id,
         c.name,
         c.phone,
         coalesce(c.balance, 0),
         lv.last_visit_at,
         case
           when p_lat is not null and p_lng is not null
                and c.latitude is not null and c.longitude is not null
           then round((
             6371 * acos(
               least(1, greatest(-1,
                 sin(radians(c.latitude)) * sin(radians(p_lat))
                 + cos(radians(c.latitude)) * cos(radians(p_lat))
                 * cos(radians(c.longitude - p_lng))
               ))
             )
           )::numeric, 1)
           else null
         end as distance_km,
         pl.source
    from public.rep_visit_plan pl
    join public.customers c
      on c.id = pl.customer_id and c.company_id = pl.company_id
    left join lateral (
      select max(v.visit_date) as last_visit_at
        from public.sales_rep_visits v
       where v.company_id = pl.company_id
         and v.sales_rep_id = pl.sales_rep_id
         and v.customer_id = pl.customer_id
    ) lv on true
   where pl.company_id = p_company_id
     and pl.sales_rep_id = p_sales_rep_id
     and pl.plan_date = v_today
     and pl.status = 'planned'
   order by distance_km nulls last, coalesce(c.balance, 0) desc, c.name;
end;
$function$;
revoke all on function public.get_rep_visit_plan(uuid, uuid, date, numeric, numeric) from public, anon;
grant execute on function public.get_rep_visit_plan(uuid, uuid, date, numeric, numeric) to authenticated, service_role;

-- get_rep_visits(uuid, uuid, date, date)
CREATE OR REPLACE FUNCTION public.get_rep_visits(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, visit_date timestamp with time zone, latitude numeric, longitude numeric, purpose text, notes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_tz      text;
  v_from_ts timestamptz;
  v_to_ts   timestamptz;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  -- الحماية: المُنادي لازم يكون المندوب نفسه، أو owner/admin/manager في نفس الشركة.
  if p_sales_rep_id is distinct from public.current_sales_rep_id(p_company_id)
     and not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: rep % is not the caller', p_sales_rep_id
      using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_ts := case when p_from_date is null then null
                    else (p_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when p_to_date is null then null
                    else ((p_to_date + 1)::timestamp at time zone v_tz) end;

  return query
    select
      v.id, v.customer_id, c.name as customer_name, v.visit_date,
      v.latitude, v.longitude, v.purpose, v.notes
    from public.sales_rep_visits v
    left join public.customers c
      on c.id = v.customer_id and c.company_id = v.company_id
    where v.company_id    = p_company_id
      and v.sales_rep_id  = p_sales_rep_id
      and (v_from_ts is null or v.visit_date >= v_from_ts)
      and (v_to_ts   is null or v.visit_date <  v_to_ts)
    order by v.visit_date desc;
end;
$function$;
revoke all on function public.get_rep_visits(uuid, uuid, date, date) from public, anon;
grant execute on function public.get_rep_visits(uuid, uuid, date, date) to authenticated, service_role;

-- get_rep_visits_v2(uuid, uuid, date, date)
CREATE OR REPLACE FUNCTION public.get_rep_visits_v2(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, visit_date timestamp with time zone, latitude numeric, longitude numeric, purpose text, notes text, outcome text, sale_id uuid, payment_id uuid, invoice_number text, payment_amount numeric)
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
    v.id,
    v.customer_id,
    c.name,
    v.visit_date,
    v.latitude,
    v.longitude,
    v.purpose,
    v.notes,
    v.outcome,
    v.sale_id,
    v.payment_id,
    s.invoice_number,
    -- مبلغ التحصيل لو الزيارة اتولد عنها إيصال، وإلا إجمالي الفاتورة
    -- (الفاتورة الملغية ما بتتحسبش)
    coalesce(
      cp.amount,
      case
        when s.id is not null and coalesce(s.status, '') <> 'cancelled' then s.total
      end
    ) as payment_amount
  from public.sales_rep_visits v
  left join public.customers c
    on c.id = v.customer_id and c.company_id = v.company_id
  left join public.sales s
    on s.id = v.sale_id and s.company_id = v.company_id
  left join public.customer_payments cp
    on cp.id = v.payment_id and cp.company_id = v.company_id
  where v.company_id   = p_company_id
    and v.sales_rep_id = p_sales_rep_id
    and (p_from_date is null or v.visit_date::date >= p_from_date)
    and (p_to_date   is null or v.visit_date::date <= p_to_date)
  order by v.visit_date desc;
end;
$function$;
revoke all on function public.get_rep_visits_v2(uuid, uuid, date, date) from public, anon;
grant execute on function public.get_rep_visits_v2(uuid, uuid, date, date) to authenticated, service_role;

-- remove_rep_visit_plan(uuid)
CREATE OR REPLACE FUNCTION public.remove_rep_visit_plan(p_plan_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  update public.rep_visit_plan pl
     set status = 'cancelled',
         updated_at = now()
   where pl.id = p_plan_id
     and exists (
       select 1 from public.sales_reps sr
        where sr.id = pl.sales_rep_id
          and sr.company_id = pl.company_id
          and (sr.user_id = auth.uid()
               or public.has_company_role(pl.company_id,
                                          array['owner','admin','manager']))
     );

  if not found then
    raise exception 'Plan row % not found for this user', p_plan_id
      using errcode = '42501';
  end if;
end;
$function$;
revoke all on function public.remove_rep_visit_plan(uuid) from public, anon;
grant execute on function public.remove_rep_visit_plan(uuid) to authenticated, service_role;

-- rep_target_value(uuid, uuid, uuid, text, date)
CREATE OR REPLACE FUNCTION public.rep_target_value(p_company_id uuid, p_sales_rep_id uuid, p_rep_id uuid, p_kind text, p_month date)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with own as (
    select amount, rate
    from public.rep_target_settings
    where company_id = p_company_id
      and kind = p_kind
      and sales_rep_id is not distinct from p_sales_rep_id
      and effective_from <= date_trunc('month', p_month)::date
    order by effective_from desc
    limit 1
  ),
  company_default as (
    select amount, rate
    from public.rep_target_settings
    where company_id = p_company_id
      and kind = p_kind
      and sales_rep_id is null
      and effective_from <= date_trunc('month', p_month)::date
    order by effective_from desc
    limit 1
  ),
  legacy as (
    select target, commission from public.reps where id = p_rep_id
  )
  select case p_kind
    when 'monthly_target' then
      coalesce(
        (select amount from own),
        (select amount from company_default),
        (select target from legacy)
      )
    else
      coalesce(
        (select rate from own),
        (select rate from company_default),
        (select commission from legacy)
      )
  end;
$function$;
revoke all on function public.rep_target_value(uuid, uuid, uuid, text, date) from public, anon;
grant execute on function public.rep_target_value(uuid, uuid, uuid, text, date) to authenticated, service_role;

-- report_error(text, text, text, text, text, text, text, text, text, uuid, jsonb)
CREATE OR REPLACE FUNCTION public.report_error(p_fingerprint text, p_message text, p_kind text DEFAULT NULL::text, p_severity text DEFAULT 'error'::text, p_screen text DEFAULT NULL::text, p_stack text DEFAULT NULL::text, p_app text DEFAULT NULL::text, p_app_version text DEFAULT NULL::text, p_platform text DEFAULT NULL::text, p_company_id uuid DEFAULT NULL::uuid, p_context jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user  uuid := auth.uid();
  v_hour  int;
  v_group public.error_groups;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_fingerprint is null or length(p_fingerprint) < 8 then
    raise exception 'fingerprint required' using errcode = '22023';
  end if;

  -- سقف 300 حدث في الساعة لكل مستخدم: حماية من حلقة أخطاء تغرق القاعدة
  select count(*) into v_hour
    from public.error_samples
   where user_id = v_user and occurred_at > now() - interval '1 hour';
  if v_hour >= 300 then
    return;
  end if;

  insert into public.error_groups (
    fingerprint, app, kind, severity, message, screen, company_id
  ) values (
    p_fingerprint, p_app, p_kind, coalesce(p_severity, 'error'), p_message, p_screen, p_company_id
  )
  on conflict (fingerprint) do update
    set last_seen   = now(),
        occurrences = public.error_groups.occurrences + 1,
        severity    = coalesce(excluded.severity, public.error_groups.severity),
        status      = case when public.error_groups.status = 'resolved' then 'open'
                           else public.error_groups.status end
  returning * into v_group;

  insert into public.error_samples (
    fingerprint, app_version, platform, user_id, company_id, stack, context
  ) values (
    p_fingerprint, p_app_version, p_platform, v_user, p_company_id, p_stack, p_context
  );
end;
$function$;
revoke all on function public.report_error(text, text, text, text, text, text, text, text, text, uuid, jsonb) from public, anon;
grant execute on function public.report_error(text, text, text, text, text, text, text, text, text, uuid, jsonb) to authenticated, service_role;

-- report_perf(text, numeric, text, text, text, text, uuid, jsonb)
CREATE OR REPLACE FUNCTION public.report_perf(p_metric text, p_value_ms numeric, p_screen text DEFAULT NULL::text, p_app text DEFAULT NULL::text, p_app_version text DEFAULT NULL::text, p_platform text DEFAULT NULL::text, p_company_id uuid DEFAULT NULL::uuid, p_meta jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_hour int;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_metric is null or p_value_ms is null then
    raise exception 'metric and value required' using errcode = '22023';
  end if;

  select count(*) into v_hour
    from public.perf_samples
   where user_id = v_user and occurred_at > now() - interval '1 hour';
  if v_hour >= 600 then
    return;
  end if;

  insert into public.perf_samples (
    app, app_version, platform, company_id, user_id, screen, metric, value_ms, meta
  ) values (
    p_app, p_app_version, p_platform, p_company_id, v_user, p_screen, p_metric, p_value_ms, p_meta
  );
end;
$function$;
revoke all on function public.report_perf(text, numeric, text, text, text, text, uuid, jsonb) from public, anon;
grant execute on function public.report_perf(text, numeric, text, text, text, text, uuid, jsonb) to authenticated, service_role;

-- set_rep_target(uuid, uuid, text, numeric, numeric, date)
CREATE OR REPLACE FUNCTION public.set_rep_target(p_company_id uuid, p_sales_rep_id uuid, p_kind text, p_amount numeric, p_rate numeric, p_effective_from date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id     uuid;
  v_rep_id uuid;
  v_from   date;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can set a target'
      using errcode = '42501';
  end if;

  if p_kind not in ('monthly_target', 'net_sales_commission') then
    raise exception 'Unknown target kind: %', p_kind using errcode = '22023';
  end if;

  v_from := date_trunc('month', coalesce(p_effective_from, current_date))::date;

  if p_sales_rep_id is not null then
    select rep_id into v_rep_id
    from public.sales_reps
    where id = p_sales_rep_id and company_id = p_company_id;
    if not found then
      raise exception 'Rep % is not in company %', p_sales_rep_id, p_company_id
        using errcode = '22023';
    end if;
  end if;

  insert into public.rep_target_settings (
    company_id, sales_rep_id, rep_id, effective_from, kind, amount, rate, created_by
  )
  values (
    p_company_id, p_sales_rep_id, v_rep_id, v_from, p_kind,
    case when p_kind = 'monthly_target' then p_amount end,
    case when p_kind = 'net_sales_commission' then p_rate end,
    auth.uid()
  )
  on conflict (
    company_id,
    coalesce(sales_rep_id, '00000000-0000-0000-0000-000000000000'::uuid),
    effective_from,
    kind
  )
  do update set
    amount     = excluded.amount,
    rate       = excluded.rate,
    rep_id     = excluded.rep_id,
    created_by = excluded.created_by,
    created_at = now()
  returning id into v_id;

  return v_id;
end;
$function$;
revoke all on function public.set_rep_target(uuid, uuid, text, numeric, numeric, date) from public, anon;
grant execute on function public.set_rep_target(uuid, uuid, text, numeric, numeric, date) to authenticated, service_role;

do $$
declare
  v_missing text;
begin
  select string_agg(f, ', ') into v_missing from unnest(array['_custody_main_treasury','add_rep_visit_plan','attach_rep_visit_result','clear_rep_target','create_rep_customer','create_rep_customer_inner','create_rep_customer_payment','create_rep_sale_return','create_rep_sale_return_v2','create_rep_visit','create_rep_visit_inner','create_rep_visit_v2','current_sales_rep_id','custody_transfer_cash','get_rep_custody_dashboard','get_rep_custody_ledger_cash','get_rep_dashboard','get_rep_own_stock','get_rep_returns','get_rep_stock_requests','get_rep_targets_commissions','get_rep_targets_commissions_base','get_rep_visit_followups','get_rep_visit_plan','get_rep_visits','get_rep_visits_v2','remove_rep_visit_plan','rep_target_value','report_error','report_perf','set_rep_target']) f
   where not exists (select 1 from pg_proc p
                        join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = f);
  if v_missing is not null then
    raise exception 'functions missing after migration: %', v_missing;
  end if;
  raise notice '31 function(s) in place';
end $$;

commit;
