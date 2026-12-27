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
  v_item_id uuid;
  v_comp    jsonb;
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

  -- الفرع لازم يكون تابع لنفس الشركة قبل أي كتابة. الأرضية بتتحسب من تكلفة
  -- الفرع، فقبول فرع غريب (أو فرع شركة تانية) بيفتح باب اختيار فرع بتكلفة أقل.
  if p_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.branches b
     where b.id = p_branch_id
       and b.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = 'P0001';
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
    perform public.assert_sale_item_price_floor(
      p_company_id,
      (v_item->>'product_id')::uuid,
      nullif(v_item->>'unit_id', '')::uuid,
      v_price,
      p_branch_id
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
    )
    returning id into v_item_id;

    for v_comp in
      select * from jsonb_array_elements(coalesce(v_item->'components', '[]'::jsonb))
    loop
      insert into public.sale_item_components (
        company_id, sale_item_id, component_product_id, unit_id,
        quantity, conversion_factor, unit_cost, unit_price
      )
      values (
        p_company_id,
        v_item_id,
        (v_comp->>'product_id')::uuid,
        (v_comp->>'unit_id')::uuid,
        (v_comp->>'quantity')::numeric,
        public.unit_conversion_factor(
          (v_comp->>'product_id')::uuid,
          nullif(v_comp->>'unit_id', '')::uuid
        ),
        coalesce((
          select coalesce(nullif(ib.average_cost, 0), p.cost_price, 0)
            from public.products p
            left join public.inventory_balances ib
              on ib.product_id = p.id and ib.branch_id = p_branch_id
           where p.id = (v_comp->>'product_id')::uuid
        ), 0),
        coalesce((v_comp->>'unit_price')::numeric, 0)
      )
      on conflict (sale_item_id, component_product_id, unit_id) do nothing;
    end loop;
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


create or replace function public.skip_mixed_carton_stock_movement()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $fn$
declare
  v_type text;
begin
  select p.product_type into v_type
    from public.products p
   where p.id = new.product_id;

  if v_type = 'mixed_carton' then
    return null;
  end if;

  return new;
end;
$fn$;

drop trigger if exists trg_skip_mixed_carton_stock_movement on public.stock_movements;

create trigger trg_skip_mixed_carton_stock_movement
before insert on public.stock_movements
for each row
execute function public.skip_mixed_carton_stock_movement();


create or replace function public.apply_mixed_carton_stock()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $fn$
declare
  v_comp record;
  v_dir  numeric;
begin
  if tg_op = 'INSERT' then
    if new.status <> 'confirmed' then
      return new;
    end if;
    v_dir := -1;
  elsif tg_op = 'UPDATE' then
    if new.status = old.status then
      return new;
    end if;

    if old.status = 'draft' and new.status = 'confirmed' then
      v_dir := -1;
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      v_dir := 1;
    else
      return new;
    end if;
  else
    return new;
  end if;

  for v_comp in
    select c.component_product_id, c.quantity, c.conversion_factor, c.unit_cost
      from public.sale_item_components c
      join public.sale_items si on si.id = c.sale_item_id
     where si.sale_id = new.id
  loop
    insert into public.stock_movements (
      company_id, branch_id, product_id, movement_type, quantity, unit_cost,
      reference_type, reference_id, created_by
    ) values (
      new.company_id,
      new.branch_id,
      v_comp.component_product_id,
      case when v_dir < 0 then 'sale_out' else 'return_in' end,
      v_dir * v_comp.quantity * v_comp.conversion_factor,
      coalesce(v_comp.unit_cost, 0),
      'sale',
      new.id,
      auth.uid()
    );
  end loop;

  return new;
end;
$fn$;

drop trigger if exists trg_apply_mixed_carton_stock on public.sales;

create trigger trg_apply_mixed_carton_stock
after insert or update of status on public.sales
for each row
execute function public.apply_mixed_carton_stock();


create or replace function public.apply_mixed_carton_return_stock()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $fn$
declare
  v_item  record;
  v_comp  record;
  v_ratio numeric;
  v_dir   numeric;
begin
  if tg_op = 'INSERT' then
    if new.status <> 'confirmed' then
      return new;
    end if;
    v_dir := 1;
  elsif tg_op = 'UPDATE' then
    if new.status = old.status then
      return new;
    end if;

    if old.status = 'draft' and new.status = 'confirmed' then
      v_dir := 1;
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      v_dir := -1;
    else
      return new;
    end if;
  else
    return new;
  end if;

  for v_item in
    select ri.sale_item_id, ri.quantity, si.quantity as sold_quantity
      from public.sale_return_items ri
      join public.sale_items si on si.id = ri.sale_item_id
     where ri.return_id = new.id
       and exists (
         select 1 from public.sale_item_components c
          where c.sale_item_id = ri.sale_item_id
       )
  loop
    v_ratio := case
      when coalesce(v_item.sold_quantity, 0) = 0 then 0
      else least(v_item.quantity / v_item.sold_quantity, 1)
    end;

    for v_comp in
      select component_product_id, quantity, conversion_factor, unit_cost
        from public.sale_item_components
       where sale_item_id = v_item.sale_item_id
    loop
      insert into public.stock_movements (
        company_id, branch_id, product_id, movement_type, quantity, unit_cost,
        reference_type, reference_id, created_by
      ) values (
        new.company_id,
        new.branch_id,
        v_comp.component_product_id,
        case when v_dir > 0 then 'return_in' else 'sale_out' end,
        v_dir * v_comp.quantity * v_comp.conversion_factor * v_ratio,
        coalesce(v_comp.unit_cost, 0),
        'sale_return',
        new.id,
        new.created_by
      );
    end loop;
  end loop;

  return new;
end;
$fn$;

drop trigger if exists trg_apply_mixed_carton_return_stock on public.sale_returns;

create trigger trg_apply_mixed_carton_return_stock
after insert or update of status on public.sale_returns
for each row
execute function public.apply_mixed_carton_return_stock();

create or replace function public.apply_mixed_carton_stock_on_component()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $fn$
declare
  v_sale record;
begin
  select s.id, s.status, s.company_id, s.branch_id
    into v_sale
    from public.sales s
    join public.sale_items si on si.sale_id = s.id
   where si.id = new.sale_item_id;

  if v_sale.id is null or v_sale.status <> 'confirmed' then
    return new;
  end if;

  insert into public.stock_movements (
    company_id, branch_id, product_id, movement_type, quantity, unit_cost,
    reference_type, reference_id, created_by
  ) values (
    v_sale.company_id,
    v_sale.branch_id,
    new.component_product_id,
    'sale_out',
    -(new.quantity * new.conversion_factor),
    coalesce(new.unit_cost, 0),
    'sale',
    v_sale.id,
    auth.uid()
  );

  return new;
end;
$fn$;

drop trigger if exists trg_apply_mixed_carton_stock_on_component on public.sale_item_components;

create trigger trg_apply_mixed_carton_stock_on_component
after insert on public.sale_item_components
for each row
execute function public.apply_mixed_carton_stock_on_component();


create or replace function public.apply_mixed_carton_return_stock_on_item()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $fn$
declare
  v_ret   record;
  v_comp  record;
  v_ratio numeric;
  v_sold  numeric(15,4);
begin
  select r.id, r.status, r.company_id, r.branch_id, r.created_by
    into v_ret
    from public.sale_returns r
   where r.id = new.return_id;

  if v_ret.id is null or v_ret.status <> 'confirmed' then
    return new;
  end if;

  if new.sale_item_id is null then
    return new;
  end if;

  if not exists (
    select 1 from public.sale_item_components c
     where c.sale_item_id = new.sale_item_id
  ) then
    return new;
  end if;

  select si.quantity into v_sold
    from public.sale_items si
   where si.id = new.sale_item_id;

  v_ratio := case
    when coalesce(v_sold, 0) = 0 then 0
    else least(new.quantity / v_sold, 1)
  end;

  for v_comp in
    select component_product_id, quantity, conversion_factor, unit_cost
      from public.sale_item_components
     where sale_item_id = new.sale_item_id
  loop
    insert into public.stock_movements (
      company_id, branch_id, product_id, movement_type, quantity, unit_cost,
      reference_type, reference_id, created_by
    ) values (
      v_ret.company_id,
      v_ret.branch_id,
      v_comp.component_product_id,
      'return_in',
      v_comp.quantity * v_comp.conversion_factor * v_ratio,
      coalesce(v_comp.unit_cost, 0),
      'sale_return',
      v_ret.id,
      v_ret.created_by
    );
  end loop;

  return new;
end;
$fn$;

drop trigger if exists trg_apply_mixed_carton_return_stock_on_item on public.sale_return_items;

create trigger trg_apply_mixed_carton_return_stock_on_item
after insert on public.sale_return_items
for each row
execute function public.apply_mixed_carton_return_stock_on_item();
