-- 202612191000_warehouse_scoped_stock.sql
--
-- قاعدة محمد (2026-12-19): «المفروض كل مخزن لوحده ميظهرش في المخازن الاخري».
--
-- المشكلة: الرصيد اللي الشاشات بتقراه (`inventory_balances`) مفتاحه
-- (branch_id, product_id) — رقم واحد للفرع كله. المخزن كان مجرد لافتة على
-- الحركة، فأي بضاعة داخلة مخزن بتظهر متاحة للبيع من أي مخزن تاني في الفرع.
--
-- اللي بيتغير:
--   1. الرصيد لكل (مخزن, صنف) موجود أصلاً في `warehouse_balances` (view على
--      دفتر الحركات) — الميجريشن مابيعملش جدول رصيد تاني ولا بيكتب رصيد
--      موازي، كل حاجة بتقرا من الـview. `inventory_balances` (رصيد الفرع)
--      بيفضل زي ما هو، و`apply_stock_movement` لسه بيكتبه عشان تقارير الفرع.
--   2. `warehouses.is_default`: المخزن الافتراضي للفرع (واحد لكل فرع).
--   3. المستندات بقت تعرف مخزنها: `sales.warehouse_id`،
--      `stock_count_sessions.warehouse_id` (وكمان المشتريات والمرتجعات،
--      بيتستخدموا في الميجريشن اللي بعدها).
--   4. `stock_movements_fill_warehouse` بيقرأ مخزن المستند الأول.
--   5. `apply_stock_movement` بيفحص ويكتب على رصيد المخزن، مش على صافي الفرع.
--   6. دوال جديدة **زيادة** (مش استبدال) عشان التطبيق ينشر بأمان قبل/بعد:
--      `set_sale_warehouse`, `set_stock_count_warehouse`,
--      `get_pos_catalogue_warehouse`.
--      الدوال القديمة (`create_sale_draft`, `create_stock_count_session`,
--      `get_pos_catalogue`) ما اتلمستش — التطبيق بينده الجديدة ولو مش موجودة
--      بيرجع للقديمة (PGRST202).
--
-- الثابت: مجموع أرصدة المخازن الرئيسية للفرع = `inventory_balances` للفرع.
-- أي فرق قديم بيطلع **تنبيه** في مخرجات التشغيل (شركة/فرع/صنف والرقمين)،
-- مش إيقاف: الدفتر هو مصدر الحقيقة، ومش بنعدّل أرصدة عشان نوافق الميجريشن.

begin;

-- ===========================================================================
-- 1) المخزن الافتراضي للفرع
-- ===========================================================================

alter table public.warehouses
  add column if not exists is_default boolean not null default false;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'warehouses_default_is_main'
      and conrelid = 'public.warehouses'::regclass
  ) then
    alter table public.warehouses
      add constraint warehouses_default_is_main
      check (not is_default or kind = 'main');
  end if;
end $$;

create unique index if not exists warehouses_one_default_per_branch
  on public.warehouses (company_id, branch_id)
  where is_default and kind = 'main';

create or replace function public.warehouses_single_default()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.is_default then
    update public.warehouses
       set is_default = false, updated_at = now()
     where company_id = new.company_id
       and branch_id  = new.branch_id
       and id <> new.id
       and is_default;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_warehouses_single_default on public.warehouses;
create trigger trg_warehouses_single_default
  before insert or update of is_default on public.warehouses
  for each row execute function public.warehouses_single_default();

-- أقدم مخزن رئيسي نشط في كل فرع يبقى الافتراضي — نفس القاعدة اللي
-- `stock_movements_fill_warehouse` كان بيستخدمها، فمفيش فرع بيتغير سلوكه.
with ranked as (
  select w.id,
         row_number() over (
           partition by w.company_id, w.branch_id
           order by w.created_at nulls last, w.id
         ) as rn
  from public.warehouses w
  where w.kind = 'main'
    and w.is_active is not false
    and w.branch_id is not null
)
update public.warehouses w
   set is_default = true
  from ranked r
 where w.id = r.id
   and r.rn = 1
   and w.is_default is not true;

-- ===========================================================================
-- 4) المخزن اللي الحركة بتتكتب عليه: المستند الأول
-- ===========================================================================

do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'stock_movements_fill_warehouse' limit 1;

  if v_def is null then
    raise exception 'stock_movements_fill_warehouse مش موجودة';
  end if;
  if v_def not like '%المخزن الرئيسي بتاع الفرع%' then
    raise exception 'نسخة stock_movements_fill_warehouse على القاعدة مختلفة عن 202612120021 — وقف ومتكمّلش';
  end if;
end $$;

create or replace function public.stock_movements_fill_warehouse()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sales_rep uuid;
  v_doc_wh    uuid;
begin
  if new.warehouse_id is not null or new.branch_id is null then
    return new;
  end if;

  -- (0) مخزن المستند: الفاتورة/الجرد اللي الحركة طالعة منه.
  if new.reference_type is not null and new.reference_id is not null then
    if new.reference_type = 'sale' then
      select s.warehouse_id into v_doc_wh
        from public.sales s where s.id = new.reference_id limit 1;
    elsif new.reference_type = 'purchase' then
      select p.warehouse_id into v_doc_wh
        from public.purchases p where p.id = new.reference_id limit 1;
    elsif new.reference_type = 'sale_return' then
      select r.warehouse_id into v_doc_wh
        from public.sale_returns r where r.id = new.reference_id limit 1;
    elsif new.reference_type = 'stock_count' then
      select c.warehouse_id into v_doc_wh
        from public.stock_count_sessions c where c.id = new.reference_id limit 1;
    end if;

    if v_doc_wh is not null then
      new.warehouse_id := v_doc_wh;
      return new;
    end if;
  end if;

  -- (1) بيع مندوب: مخزن العهدة بتاعه.
  if new.reference_type = 'sale' and new.reference_id is not null then
    select s.sales_rep_id into v_sales_rep
      from public.sales s where s.id = new.reference_id limit 1;

    if v_sales_rep is not null then
      select w.id into new.warehouse_id
        from public.warehouses w
       where w.company_id = new.company_id
         and w.sales_rep_id = v_sales_rep
         and w.kind = 'rep_custody'
         and w.is_active is not false
       order by w.id
       limit 1;

      if new.warehouse_id is not null then
        return new;
      end if;
    end if;
  end if;

  -- (2) الافتراضي: المخزن المعلّم افتراضي للفرع، وإلا الأقدم (سلوك ما قبل 20261219).
  select w.id into new.warehouse_id
    from public.warehouses w
   where w.company_id = new.company_id
     and w.branch_id  = new.branch_id
     and w.kind       = 'main'
     and w.is_active is not false
   order by w.is_default desc, w.created_at nulls last, w.id
   limit 1;

  return new;
end;
$$;

drop trigger if exists stock_movements_fill_warehouse on public.stock_movements;
drop trigger if exists aa_stock_movements_fill_warehouse on public.stock_movements;
-- الاسم مقصود يبدأ بـ aa: ترتيب تريجرات BEFORE INSERT أبجدي بالاسم، فلازم
-- يشتغل قبل apply_stock_movement.
create trigger aa_stock_movements_fill_warehouse
  before insert on public.stock_movements
  for each row execute function public.stock_movements_fill_warehouse();

-- ===========================================================================
-- 5) apply_stock_movement: بيكتب ويفحص على رصيد المخزن
--    (الأساس: نسخة 202612140110 — نفس الجسم، زائد رصيد المخزن)
-- ===========================================================================

do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'apply_stock_movement' limit 1;

  if v_def is null then
    raise exception 'apply_stock_movement مش موجودة';
  end if;
  if v_def not like '%custody_out without a source warehouse%'
     or v_def not like '%quantity_on_hand + new.quantity%' then
    raise exception 'نسخة apply_stock_movement على القاعدة مختلفة عن 202612140110 — وقف ومتكمّلش';
  end if;
end $$;

CREATE OR REPLACE FUNCTION public.apply_stock_movement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_qty      numeric(15,4);
  v_avg      numeric(15,4);
  v_new_qty  numeric(15,4);
  v_new_avg  numeric(15,4);
  v_in_cost  numeric(15,4);
  v_is_rep   boolean := false;
  v_rep_id   uuid;
  v_rep_wh   uuid;
  v_avail    numeric;
  v_prod_cost numeric(15,4);
  v_src_branch uuid;
  v_src_avg    numeric(15,4);
  v_wh_qty   numeric(15,4);
begin
  -- 0أ. التحويل بين الفروع: الحركة الواردة بتاخد متوسط تكلفة الفرع المصدر.
  if new.movement_type = 'transfer_in' and new.unit_cost is null
     and new.reference_type = 'transfer' and new.reference_id is not null then

    select sm.branch_id into v_src_branch
      from public.stock_movements sm
     where sm.reference_type = 'transfer'
       and sm.reference_id = new.reference_id
       and sm.product_id    = new.product_id
       and sm.movement_type = 'transfer_out'
     order by sm.created_at, sm.id
     limit 1;

    if v_src_branch is not null then
      select average_cost into v_src_avg
        from public.inventory_balances
       where branch_id = v_src_branch and product_id = new.product_id;

      new.unit_cost := coalesce(v_src_avg, 0);
    end if;
  end if;

  -- 0ب. تكلفة الوحدة الواردة لو الحركة جاية من غير unit_cost.
  if new.unit_cost is null and new.quantity > 0 then
    select nullif(cost_price, 0) into v_prod_cost
      from public.products where id = new.product_id;
    if v_prod_cost is not null then
      new.unit_cost := v_prod_cost;
    end if;
  end if;

  -- 1. المبيعات والمرتجعات
  if new.reference_type in ('sale', 'sale_return') and new.reference_id is not null then
    if new.reference_type = 'sale' then
      select sales_rep_id into v_rep_id from public.sales where id = new.reference_id;
    else
      select sales_rep_id into v_rep_id from public.sale_returns where id = new.reference_id;
    end if;

    if v_rep_id is not null then
      select warehouse_id into v_rep_wh from public.sales_reps where id = v_rep_id;
      if v_rep_wh is not null then
        new.warehouse_id := v_rep_wh; -- توجيه الحركة لمخزن العهدة
      end if;
    end if;
  end if;

  -- 2. حركة عهدة (نقل بين المخزن الرئيسي ومخزن العهدة).
  if new.movement_type in ('custody_in', 'custody_out')
     or new.reference_type = 'custody_transfer' then

    if new.quantity < 0 then
      if new.warehouse_id is null then
        raise exception 'custody_out without a source warehouse for product %', new.product_id
          using errcode = 'check_violation';
      end if;

      select coalesce(quantity_on_hand, 0) into v_avail
        from public.warehouse_balances
       where warehouse_id = new.warehouse_id
         and product_id   = new.product_id;

      if coalesce(v_avail, 0) < 0 then
        raise exception 'Insufficient stock in source warehouse % for product %: available %, attempted %',
          new.warehouse_id, new.product_id, coalesce(v_avail, 0) - new.quantity, abs(new.quantity)
          using errcode = 'check_violation';
      end if;
    end if;

    if new.warehouse_id is not null then
      select (kind = 'rep_custody') into v_is_rep
        from public.warehouses where id = new.warehouse_id;
    end if;

    if coalesce(v_is_rep, false) then
      return new;  -- جانب العهدة: ما يمسّش أرصدة الفرع
    end if;

    -- جانب الفرع: الصافي يتغيّر بالحركة نفسها، ومتوسط التكلفة ما يتغيّرش.
    insert into public.inventory_balances (company_id, branch_id, product_id, quantity_on_hand, average_cost)
    values (new.company_id, new.branch_id, new.product_id, 0, 0)
    on conflict (branch_id, product_id) do nothing;

    update public.inventory_balances
       set quantity_on_hand = quantity_on_hand + new.quantity,
           last_movement_at = now()
     where branch_id = new.branch_id and product_id = new.product_id;

    return new;
  end if;

  -- 2ب. حركة على مخزن عهدة من غير النوعين فوق: ما تمسّش أرصدة الفرع.
  if new.warehouse_id is not null then
    select (kind = 'rep_custody') into v_is_rep from public.warehouses where id = new.warehouse_id;

    if coalesce(v_is_rep, false) then
      if new.quantity < 0 then
        select coalesce(quantity_on_hand, 0) into v_avail
        from public.warehouse_balances
        where warehouse_id = new.warehouse_id and product_id = new.product_id;

        if coalesce(v_avail, 0) < 0 then
          raise exception 'Insufficient custody stock for product %: available %, attempted %',
            new.product_id, coalesce(v_avail, 0) - new.quantity, abs(new.quantity) using errcode = 'check_violation';
        end if;
      end if;
      return new;
    end if;
  end if;

  -- 3. الحركة العادية: رصيد الفرع + رصيد المخزن
  insert into public.inventory_balances (company_id, branch_id, product_id, quantity_on_hand, average_cost)
  values (new.company_id, new.branch_id, new.product_id, 0, 0)
  on conflict (branch_id, product_id) do nothing;

  select quantity_on_hand, average_cost into v_qty, v_avg
    from public.inventory_balances where branch_id = new.branch_id and product_id = new.product_id for update;

  if new.quantity < 0 then
    v_new_qty := v_qty + new.quantity;
    if v_new_qty < 0 then
      raise exception 'Insufficient stock for branch %, product %: current %, attempted %', new.branch_id, new.product_id, v_qty, new.quantity using errcode = 'check_violation';
    end if;
    v_new_avg := v_avg;
  else
    v_in_cost := coalesce(new.unit_cost, nullif(v_avg, 0), 0);
    v_new_qty := v_qty + new.quantity;
    if v_new_qty = 0 then v_new_avg := 0; else v_new_avg := (v_qty * v_avg + new.quantity * v_in_cost) / v_new_qty; end if;
  end if;

  update public.inventory_balances
     set quantity_on_hand = v_new_qty, average_cost = v_new_avg, last_movement_at = now()
   where branch_id = new.branch_id and product_id = new.product_id;

  -- رصيد المخزن اللي الحركة عليه: ده اللي بيخلي كل مخزن لوحده.
  --
  -- الرصيد بيتقرا من `warehouse_balances` — view على دفتر الحركات نفسه.
  -- مفيش جدول رصيد تاني بيتكتب، فالدفتر هو مصدر الحقيقة الوحيد.
  -- الحركة الحالية داخلة في الـview (التريجر AFTER)، فالمتاح قبلها =
  -- الرصيد الظاهر ناقص كمية الحركة.
  if new.warehouse_id is not null then
    select coalesce(sum(ws.quantity_on_hand), 0) into v_wh_qty
      from public.warehouse_balances ws
     where ws.warehouse_id = new.warehouse_id
       and ws.product_id   = new.product_id;

    if coalesce(v_wh_qty, 0) < 0 then
      raise exception 'Insufficient stock in warehouse % for product %: available %, attempted %',
        new.warehouse_id, new.product_id, coalesce(v_wh_qty, 0) - new.quantity, abs(new.quantity)
        using errcode = 'check_violation';
    end if;
  end if;

  return new;
end;
$function$;

-- ===========================================================================
-- 6) المستندات: مخزن البيع والجرد والمشتريات والمرتجعات
-- ===========================================================================

alter table public.sales
  add column if not exists warehouse_id uuid references public.warehouses (id);
create index if not exists idx_sales_warehouse on public.sales (warehouse_id);

alter table public.stock_count_sessions
  add column if not exists warehouse_id uuid references public.warehouses (id);
create index if not exists idx_stock_count_sessions_warehouse
  on public.stock_count_sessions (warehouse_id);

alter table public.purchases
  add column if not exists warehouse_id uuid references public.warehouses (id);
create index if not exists idx_purchases_warehouse on public.purchases (warehouse_id);

alter table public.sale_returns
  add column if not exists warehouse_id uuid references public.warehouses (id);
create index if not exists idx_sale_returns_warehouse on public.sale_returns (warehouse_id);

-- ---------------------------------------------------------------------------
-- set_sale_warehouse: الفاتورة بتتعلّم مخزنها قبل التأكيد
-- (بدل ما نلمس create_sale_draft — التطبيق بينده الدالة دي بعد إنشاء المسودة)
-- ---------------------------------------------------------------------------

create or replace function public.set_sale_warehouse(
  p_sale_id uuid,
  p_warehouse_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_company uuid;
  v_branch  uuid;
  v_status  text;
  v_wh      uuid;
begin
  select company_id, branch_id, status into v_company, v_branch, v_status
    from public.sales where id = p_sale_id;

  if v_company is null then
    raise exception 'الفاتورة مش موجودة' using errcode = '22023';
  end if;

  if not public.is_company_member(v_company) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  -- المخزن بيتغير على المسودة بس. بعد التأكيد الحركة اتكتبت خلاص.
  if v_status <> 'draft' then
    raise exception 'الفاتورة مش مسودة — المخزن ما يتغيرش بعد التأكيد'
      using errcode = '22023';
  end if;

  select w.id into v_wh
    from public.warehouses w
   where w.id = p_warehouse_id
     and w.company_id = v_company
     and w.kind = 'main'
     and w.is_active is not false
     and (w.branch_id = v_branch or w.branch_id is null);

  if v_wh is null then
    raise exception 'المخزن مش تابع للفرع أو مش مخزن رئيسي: %', p_warehouse_id
      using errcode = '22023';
  end if;

  update public.sales set warehouse_id = v_wh where id = p_sale_id;
  return v_wh;
end;
$$;

revoke all on function public.set_sale_warehouse(uuid, uuid) from public, anon;
grant execute on function public.set_sale_warehouse(uuid, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- set_stock_count_warehouse: الجرد بيتعمل لمخزن واحد
-- بيعلّم الجلسة المخزن ويعيد بناء البنود من رصيد المخزن ده.
-- ---------------------------------------------------------------------------

create or replace function public.set_stock_count_warehouse(
  p_session_id uuid,
  p_warehouse_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_company uuid;
  v_branch  uuid;
  v_status  text;
  v_wh      uuid;
  v_open_session uuid;
begin
  select company_id, branch_id, status into v_company, v_branch, v_status
    from public.stock_count_sessions where id = p_session_id;

  if v_company is null then
    raise exception 'جلسة الجرد مش موجودة' using errcode = '22023';
  end if;

  if not public.is_company_member(v_company) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  if public.has_permission(v_company, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust' using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'جلسة الجرد مش مسودة — المخزن ما يتغيرش' using errcode = '22023';
  end if;

  select w.id into v_wh
    from public.warehouses w
   where w.id = p_warehouse_id
     and w.company_id = v_company
     and w.kind = 'main'
     and w.is_active is not false
     and (w.branch_id = v_branch or w.branch_id is null);

  if v_wh is null then
    raise exception 'المخزن مش تابع للفرع أو مش مخزن رئيسي: %', p_warehouse_id
      using errcode = '22023';
  end if;

  -- مخزن واحد ما يتجردش مرتين في نفس الوقت: لو فيه جلسة مسودة تانية لنفس
  -- المخزن، بنوقف ونقول رقمها بدل ما نعمل جردين متوازيين على نفس البضاعة.
  select id into v_open_session
    from public.stock_count_sessions
   where company_id = v_company
     and warehouse_id = v_wh
     and status = 'draft'
     and id <> p_session_id
   limit 1;

  if v_open_session is not null then
    raise exception 'في جلسة جرد مفتوحة على المخزن ده بالفعل: %', v_open_session
      using errcode = '23505';
  end if;

  update public.stock_count_sessions
     set warehouse_id = v_wh, updated_at = now()
   where id = p_session_id;

  -- إعادة بناء البنود: الرصيد المتوقع بقى رصيد المخزن، وأي إدخال سابق
  -- كان على أرقام الفرع فمش صالح.
  delete from public.stock_count_items where session_id = p_session_id;

  insert into public.stock_count_items (
    company_id, session_id, product_id, unit_id, expected_quantity
  )
  select
    v_company,
    p_session_id,
    ws.product_id,
    p.default_unit_id,
    ws.quantity_on_hand
  from public.warehouse_balances ws
  join public.products p
    on p.id = ws.product_id
   and p.company_id = v_company
  where ws.company_id   = v_company
    and ws.warehouse_id = v_wh;

  insert into public.stock_count_items (
    company_id, session_id, product_id, unit_id, expected_quantity
  )
  select
    v_company,
    p_session_id,
    p.id,
    p.default_unit_id,
    0
  from public.products p
  where p.company_id = v_company
    and p.is_active = true
    and not exists (
      select 1 from public.stock_count_items sci
      where sci.session_id = p_session_id
        and sci.product_id = p.id
    );

  return v_wh;
end;
$$;

revoke all on function public.set_stock_count_warehouse(uuid, uuid) from public, anon;
grant execute on function public.set_stock_count_warehouse(uuid, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- get_pos_catalogue_warehouse: نفس الكتالوج، ورصيد المخزن المختار
-- ---------------------------------------------------------------------------

create or replace function public.get_pos_catalogue_warehouse(
  p_company_id uuid,
  p_branch_id uuid,
  p_warehouse_id uuid
)
 returns table(product_id uuid, product_name text, default_unit_id uuid, default_unit_name text, default_price numeric, min_price numeric, max_price numeric, barcode text, sku text, stock_qty numeric, extra_units jsonb)
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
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
        select ws.quantity_on_hand
        from public.warehouse_balances ws
        where ws.product_id = p.id and ws.warehouse_id = p_warehouse_id
        limit 1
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

revoke all on function public.get_pos_catalogue_warehouse(uuid, uuid, uuid) from public, anon;
grant execute on function public.get_pos_catalogue_warehouse(uuid, uuid, uuid) to authenticated, service_role;



-- ===========================================================================
-- 6) المشتريات: مخزن الفاتورة، ومرتجع الشراء بيرجع منه
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- set_purchase_warehouse: الفاتورة بتتعلّم مخزنها وهي مسودة
-- ---------------------------------------------------------------------------

create or replace function public.set_purchase_warehouse(
  p_purchase_id uuid,
  p_warehouse_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_company uuid;
  v_branch  uuid;
  v_status  text;
  v_wh      uuid;
begin
  select company_id, branch_id, status into v_company, v_branch, v_status
    from public.purchases where id = p_purchase_id;

  if v_company is null then
    raise exception 'فاتورة الشراء مش موجودة' using errcode = '22023';
  end if;

  if not public.is_company_member(v_company) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'الفاتورة مش مسودة — المخزن ما يتغيرش بعد التأكيد'
      using errcode = '22023';
  end if;

  select w.id into v_wh
    from public.warehouses w
   where w.id = p_warehouse_id
     and w.company_id = v_company
     and w.kind = 'main'
     and w.is_active is not false
     and (w.branch_id = v_branch or w.branch_id is null);

  if v_wh is null then
    raise exception 'المخزن مش تابع للفرع أو مش مخزن رئيسي: %', p_warehouse_id
      using errcode = '22023';
  end if;

  update public.purchases set warehouse_id = v_wh where id = p_purchase_id;
  return v_wh;
end;
$$;

revoke all on function public.set_purchase_warehouse(uuid, uuid) from public, anon;
grant execute on function public.set_purchase_warehouse(uuid, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- create_purchase_return: نفس الجسم الحالي، والمخزن بقى مخزن الفاتورة
-- ---------------------------------------------------------------------------

do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'create_purchase_return' limit 1;

  if v_def is null then
    raise exception 'create_purchase_return مش موجودة';
  end if;
  if v_def not like '%return_without_items%'
     or v_def not like '%no_main_warehouse%' then
    raise exception 'نسخة create_purchase_return على القاعدة مختلفة عن 202612120044 — وقف ومتكمّلش';
  end if;
end $$;

create or replace function public.create_purchase_return(
  p_company_id    uuid,
  p_branch_id     uuid,
  p_supplier_id   uuid,
  p_purchase_id   uuid,
  p_return_date   date,
  p_items         jsonb,
  p_refund_method text default 'credit',
  p_notes         text default null
)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_actor        uuid := auth.uid();
  v_year         integer := extract(year from coalesce(p_return_date, current_date))::integer;
  v_seq          integer;
  v_number       text;
  v_return_id    uuid;
  v_item         jsonb;
  v_purchase_item public.purchase_items;
  v_qty          numeric(15,4);
  v_cost         numeric(15,4);
  v_already      numeric(15,4);
  v_total        numeric(15,4) := 0;
  v_warehouse_id uuid;
  v_account_id   uuid;
  v_account_type text;
begin
  if v_actor is null then
    raise exception using errcode = 'P0001', message = 'not_authenticated';
  end if;

  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception using errcode = 'P0001', message = 'permission_denied';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception using errcode = 'P0001', message = 'return_without_items';
  end if;

  if coalesce(p_refund_method, 'credit') not in ('credit', 'cash', 'card') then
    raise exception using errcode = 'P0001', message = 'invalid_refund_method';
  end if;

  -- مخزن المرتجع = مخزن فاتورة الشراء نفسها. البضاعة اللي رجعت خرجت من
  -- المخزن اللي اتعمرت فيه، مش من أول مخزن في الفرع. ولو الفاتورة قديمة
  -- وملهاش مخزن، بنقع على الافتراضي للفرع.
  if p_purchase_id is not null then
    select p.warehouse_id into v_warehouse_id
      from public.purchases p
     where p.id = p_purchase_id
       and p.company_id = p_company_id;
  end if;

  if v_warehouse_id is null then
    select w.id into v_warehouse_id
      from public.warehouses w
     where w.company_id = p_company_id
       and w.branch_id = p_branch_id
       and w.kind = 'main'
       and w.is_active is not false
     order by w.is_default desc, w.created_at
     limit 1;
  end if;

  if v_warehouse_id is null then
    raise exception using errcode = 'P0001', message = 'no_main_warehouse';
  end if;

  -- رقم المرتجع
  insert into public.company_invoice_counters (company_id, year, last_purchase_return_number)
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_purchase_return_number =
          coalesce(public.company_invoice_counters.last_purchase_return_number, 0) + 1,
        updated_at = now()
  returning last_purchase_return_number into v_seq;

  v_number := format('PRET-%s-%s', v_year, lpad(v_seq::text, 4, '0'));

  insert into public.purchase_returns (
    company_id, branch_id, supplier_id, purchase_id, return_number,
    return_date, refund_method, notes, status, created_by
  ) values (
    p_company_id, p_branch_id, p_supplier_id, p_purchase_id, v_number,
    coalesce(p_return_date, current_date), coalesce(p_refund_method, 'credit'),
    nullif(btrim(coalesce(p_notes, '')), ''), 'confirmed', v_actor
  )
  returning id into v_return_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    v_qty := (v_item->>'quantity')::numeric;

    if v_qty is null or v_qty <= 0 then
      raise exception using errcode = 'P0001', message = 'invalid_return_quantity';
    end if;

    v_cost := null;

    -- تكلفة الشراء الأصلية من بند الفاتورة، والتحقق من الكمية.
    if nullif(btrim(coalesce(v_item->>'purchase_item_id', '')), '') is not null then
      select * into v_purchase_item
        from public.purchase_items
       where id = (v_item->>'purchase_item_id')::uuid
         and company_id = p_company_id;

      if v_purchase_item.id is null then
        raise exception using errcode = 'P0001', message = 'purchase_item_not_found';
      end if;

      select coalesce(sum(pri.quantity), 0) into v_already
        from public.purchase_return_items pri
        join public.purchase_returns pr on pr.id = pri.return_id
       where pri.purchase_item_id = v_purchase_item.id
         and pr.status = 'confirmed';

      if v_already + v_qty > v_purchase_item.quantity then
        raise exception using
          errcode = 'P0001',
          message = 'return_exceeds_purchased',
          detail  = format('purchased %s, already returned %s, asked %s',
                           v_purchase_item.quantity, v_already, v_qty);
      end if;

      v_cost := v_purchase_item.unit_cost;
    end if;

    -- لو مفيش بند فاتورة، التكلفة لازم تيجي من الطلب صراحةً.
    if v_cost is null then
      v_cost := (v_item->>'unit_cost')::numeric;
      if v_cost is null then
        raise exception using errcode = 'P0001', message = 'unit_cost_required';
      end if;
    end if;

    insert into public.purchase_return_items (
      company_id, return_id, purchase_item_id, product_id, unit_id,
      quantity, unit_cost, line_total, notes
    ) values (
      p_company_id, v_return_id,
      nullif(btrim(coalesce(v_item->>'purchase_item_id', '')), '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty, v_cost, v_qty * v_cost,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );

    v_total := v_total + (v_qty * v_cost);

    -- حركة المخزون: سالبة زي sale_out.
    insert into public.stock_movements (
      company_id, branch_id, product_id, movement_type, quantity,
      unit_cost, reference_type, reference_id, notes, created_by, unit_id, warehouse_id
    ) values (
      p_company_id, p_branch_id, (v_item->>'product_id')::uuid, 'return_out', -v_qty,
      v_cost, 'purchase_return', v_return_id, 'مرتجع شراء ' || v_number, v_actor,
      (v_item->>'unit_id')::uuid, v_warehouse_id
    );
  end loop;

  update public.purchase_returns
     set subtotal = v_total, total = v_total, updated_at = now()
   where id = v_return_id;

  -- الاسترداد النقدي: فلوس بترجع لنا، فحركة `in` على حساب النوع المطلوب.
  if coalesce(p_refund_method, 'credit') in ('cash', 'card') then
    v_account_type := case when p_refund_method = 'cash' then 'cash' else 'card' end;
    v_account_id := public.cash_default_account_id(p_company_id, v_account_type);
    if v_account_id is null then
      raise exception using errcode = 'P0001', message = 'no_cash_account';
    end if;

    insert into public.cash_transactions (
      company_id, branch_id, account_id, direction, amount,
      source_type, source_id, reference, notes, transaction_date, recorded_by
    ) values (
      p_company_id, p_branch_id, v_account_id, 'in', v_total,
      'purchase_return', v_return_id, 'مرتجع شراء ' || v_number,
      'استرداد من مورد', coalesce(p_return_date, current_date)::timestamptz, v_actor
    );
  end if;

  return v_return_id;
end;
$function$;


-- ---------------------------------------------------------------------------
-- create_purchase_with_payment: بقت بتاخد مخزن الفاتورة
-- ---------------------------------------------------------------------------

do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'create_purchase_with_payment' limit 1;

  if v_def is null then
    raise exception 'create_purchase_with_payment مش موجودة';
  end if;
  if v_def like '%p_warehouse_id%' then
    raise exception 'create_purchase_with_payment معدّلة قبل كده — وقف وراجع';
  end if;
end $$;

drop function if exists public.create_purchase_with_payment(
  uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text);

CREATE OR REPLACE FUNCTION public.create_purchase_with_payment(p_company_id uuid, p_branch_id uuid, p_supplier_id uuid, p_purchase_date date, p_items jsonb, p_discount numeric DEFAULT 0, p_tax_amount numeric DEFAULT 0, p_paid_amount numeric DEFAULT 0, p_payment_method text DEFAULT 'cash'::text, p_notes text DEFAULT NULL::text, p_invoice_number text DEFAULT NULL::text, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor        uuid := auth.uid();
  v_warehouse_id uuid;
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

  -- مخزن الفاتورة: اللي الكاشير اختاره، وإلا الافتراضي للفرع. لازم يتحدد قبل
  -- التأكيد لأن حركة المخزون بتتكتب وقتها.
  if p_warehouse_id is not null then
    select w.id into v_warehouse_id
      from public.warehouses w
     where w.id = p_warehouse_id
       and w.company_id = p_company_id
       and w.kind = 'main'
       and w.is_active is not false
       and (w.branch_id = p_branch_id or w.branch_id is null);

    if v_warehouse_id is null then
      raise exception using errcode = '22023', message = 'invalid_warehouse';
    end if;
  else
    select w.id into v_warehouse_id
      from public.warehouses w
     where w.company_id = p_company_id
       and w.branch_id = p_branch_id
       and w.kind = 'main'
       and w.is_active is not false
     order by w.is_default desc, w.created_at
     limit 1;
  end if;

  insert into public.purchases (
    company_id, branch_id, supplier_id, purchase_date, invoice_number,
    discount, tax_amount, paid_amount, payment_method, notes, status, created_by,
    warehouse_id
  ) values (
    p_company_id, p_branch_id, p_supplier_id, p_purchase_date, v_invoice,
    coalesce(p_discount, 0), coalesce(p_tax_amount, 0), 0,
    coalesce(p_payment_method, 'cash'),
    nullif(btrim(coalesce(p_notes, '')), ''), 'draft', v_actor,
    v_warehouse_id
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

revoke all on function public.create_purchase_with_payment(
  uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text, uuid)
  from public, anon;
grant execute on function public.create_purchase_with_payment(
  uuid, uuid, uuid, date, jsonb, numeric, numeric, numeric, text, text, text, uuid)
  to authenticated, service_role;



-- ---------------------------------------------------------------------------
-- تقارير المخزون: بقت تاخد مخزن اختياري
-- p_warehouse_id = null  → نفس سلوك اليوم (الفرع/الشركة)
-- p_warehouse_id = مخزن  → أرقام المخزن ده وحده
-- التوقيع القديم بيتشال عشان ميبقاش فيه overload، والنداءات القديمة
-- (p_company_id, p_branch_id) بتفضل شغالة لأن المعامل الجديد له default.
-- ---------------------------------------------------------------------------

do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'report_low_stock' limit 1;

  if v_def is null or v_def not like '%p.min_stock - coalesce(b.qty, 0)%' then
    raise exception 'نسخة report_low_stock على القاعدة مختلفة — وقف ومتكمّلش';
  end if;
end $$;

drop function if exists public.report_low_stock(uuid, uuid);

create or replace function public.report_low_stock(
  p_company_id uuid,
  p_branch_id uuid default null,
  p_warehouse_id uuid default null
)
 RETURNS TABLE(product_id uuid, product_name text, quantity_on_hand numeric, min_stock numeric, deficit numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id, sum(x.quantity_on_hand) as qty
      from (
        select ws.product_id, ws.quantity_on_hand
          from public.warehouse_balances ws
         where p_warehouse_id is not null
           and ws.company_id = p_company_id
           and ws.warehouse_id = p_warehouse_id
        union all
        select ib.product_id, ib.quantity_on_hand
          from public.inventory_balances ib
         where p_warehouse_id is null
           and ib.company_id = p_company_id
           and ib.quantity_on_hand > 0
           and (p_branch_id is null or ib.branch_id = p_branch_id)
      ) x
     group by x.product_id
  )
  select p.id,
         p.name,
         coalesce(b.qty, 0),
         p.min_stock,
         p.min_stock - coalesce(b.qty, 0)
    from public.products p
    left join b on b.product_id = p.id
   where p.company_id = p_company_id
     and p.min_stock is not null
     and p.min_stock > 0
     and coalesce(b.qty, 0) <= p.min_stock
   order by p.min_stock - coalesce(b.qty, 0) desc;
end;
$function$;

do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'report_stock_valuation' limit 1;

  if v_def is null or v_def not like '%stock_on_hand_by_product%' then
    raise exception 'نسخة report_stock_valuation على القاعدة مختلفة — وقف ومتكمّلش';
  end if;
end $$;

drop function if exists public.report_stock_valuation(uuid, uuid);

create or replace function public.report_stock_valuation(
  p_company_id uuid,
  p_branch_id uuid default null,
  p_warehouse_id uuid default null
)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, average_cost numeric, total_value numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  -- من غير مخزن: نفس التنفيذ الحالي بالحرف (الرقم ما يتغيّرش).
  if p_warehouse_id is null then
    return query
    select s.product_id, s.quantity_on_hand, s.average_cost, s.stock_value
      from public.stock_on_hand_by_product(p_company_id, p_branch_id) s
     order by s.stock_value desc;
    return;
  end if;

  -- مع مخزن: الكمية من رصيد المخزن، ومتوسط التكلفة لسه على مستوى الفرع
  -- (هو الرقم المحاسبي الوحيد اللي بنحتفظ بيه).
  return query
  with qty as (
    select ws.product_id, sum(ws.quantity_on_hand) as q
      from public.warehouse_balances ws
     where ws.company_id = p_company_id
       and ws.warehouse_id = p_warehouse_id
     group by ws.product_id
  ),
  cost as (
    select x.product_id,
           case when sum(x.quantity_on_hand) > 0
                then sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) / sum(x.quantity_on_hand)
                else 0 end as avg_cost
      from public.inventory_balances x
     where x.company_id = p_company_id
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  b as (
    select q.product_id,
           q.q as qty,
           q.q * coalesce(c.avg_cost, 0) as val
      from qty q
      left join cost c on c.product_id = q.product_id
     where q.q > 0
  )
  select b.product_id,
         b.qty,
         case when b.qty > 0 then b.val / b.qty else 0 end,
         b.val
    from b
   order by b.val desc;
end;
$function$;


do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'report_dead_stock' limit 1;

  if v_def is null or v_def not like '%order by b.val desc%' then
    raise exception 'نسخة report_dead_stock على القاعدة مختلفة — وقف ومتكمّلش';
  end if;
end $$;

drop function if exists public.report_dead_stock(uuid, uuid, timestamptz);

create or replace function public.report_dead_stock(
  p_company_id uuid,
  p_branch_id uuid default null,
  p_cutoff timestamptz default null,
  p_warehouse_id uuid default null
)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, stock_value numeric, last_sold_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with q as (
    select ws.product_id, sum(ws.quantity_on_hand) as qty
      from public.warehouse_balances ws
     where p_warehouse_id is not null
       and ws.company_id = p_company_id
       and ws.warehouse_id = p_warehouse_id
     group by ws.product_id
    union all
    select ib.product_id, sum(ib.quantity_on_hand) as qty
      from public.inventory_balances ib
     where p_warehouse_id is null
       and ib.company_id = p_company_id
       and ib.quantity_on_hand > 0
       and (p_branch_id is null or ib.branch_id = p_branch_id)
     group by ib.product_id
  ),
  cost as (
    select x.product_id,
           case when sum(x.quantity_on_hand) > 0
                then sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) / sum(x.quantity_on_hand)
                else 0 end as avg_cost
      from public.inventory_balances x
     where x.company_id = p_company_id
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  b as (
    select q.product_id, q.qty, q.qty * coalesce(c.avg_cost, 0) as val
      from q q
      left join cost c on c.product_id = q.product_id
     where q.qty > 0
  ),
  last_sold as (
    select i.product_id, max(s.sale_date) as sold_at
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
     group by i.product_id
  )
  select b.product_id,
         b.qty,
         b.val,
         ls.sold_at
    from b
    left join last_sold ls on ls.product_id = b.product_id
   where p_cutoff is null
      or ls.sold_at is null
      or ls.sold_at < p_cutoff
   order by b.val desc;
end;
$function$;

-- ---------------------------------------------------------------------------
-- get_main_warehouse_stock_for_rep: مخزن المندوب الرئيسي ورصيده هو
-- ---------------------------------------------------------------------------

do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'get_main_warehouse_stock_for_rep' limit 1;

  if v_def is null or v_def not like '%from inventory_balances ib%'
     or v_def not like '%v_main_wh%' then
    raise exception 'نسخة get_main_warehouse_stock_for_rep على القاعدة مختلفة — وقف ومتكمّلش';
  end if;
end $$;

CREATE OR REPLACE FUNCTION public.get_main_warehouse_stock_for_rep(p_company_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, barcode text, unit_id uuid, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_main_wh uuid; v_branch_id uuid;
begin
  if not exists (select 1 from sales_reps where user_id = auth.uid() and company_id = p_company_id and is_active = true) then raise exception 'Permission denied'; end if;

  select w.id, w.branch_id into v_main_wh, v_branch_id
    from warehouses w
   where w.company_id = p_company_id
     and w.kind = 'main'
     and w.is_active is not false
     and w.branch_id = (
       select sr.branch_id from sales_reps sr
        where sr.user_id = auth.uid() and sr.company_id = p_company_id and sr.is_active = true
        limit 1)
   order by w.is_default desc, w.created_at nulls last, w.id
   limit 1;

  if v_main_wh is null then
    select w.id, w.branch_id into v_main_wh, v_branch_id
      from warehouses w
     where w.company_id = p_company_id and w.kind = 'main' and w.is_active is not false
     order by w.is_default desc, w.created_at nulls last, w.id
     limit 1;
  end if;

  if v_main_wh is null then return; end if;

  -- رصيد المخزن الرئيسي نفسه، مش رصيد الفرع.
  return query
    select p.id, p.name, p.sku, nullif(btrim(coalesce(p.barcode, '')), ''),
           p.default_unit_id, u.name, wb.quantity_on_hand
    from public.warehouse_balances wb
    join products p on p.id = wb.product_id and p.company_id = p_company_id
    left join units u on u.id = p.default_unit_id
    where wb.warehouse_id = v_main_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end $function$;


-- ---------------------------------------------------------------------------
-- generate_company_alerts: تنبيه النواقص بقى لكل مخزن، واسم المخزن في النص
-- ---------------------------------------------------------------------------

do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'generate_company_alerts' limit 1;

  if v_def is null or v_def not like '%summed over every branch%' then
    raise exception 'نسخة generate_company_alerts على القاعدة مختلفة — وقف ومتكمّلش';
  end if;
end $$;

CREATE OR REPLACE FUNCTION public.generate_company_alerts(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_created   integer := 0;
  v_id        uuid;
  v_key       text;
  v_today     text := to_char(current_date, 'YYYY-MM-DD');
  v_count     integer := 0;
  v_amount    numeric(15,4) := 0;
  v_name      text;
  v_until     timestamptz;
  v_lifetime  boolean := false;
  r           record;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  if not public.is_company_member(p_company_id) then
    raise exception 'Only a company member can refresh its notifications'
      using errcode = '42501';
  end if;

  -- (a) منتجات وصلت للحد الأدنى — لكل مخزن لوحده.
  for r in
    select p.id,
           p.name,
           p.min_stock,
           w.id   as warehouse_id,
           w.name as warehouse_name,
           coalesce(ws.quantity_on_hand, 0) as qty
      from public.warehouses w
      join public.products p
        on p.company_id = w.company_id
       and p.is_active = true
       and coalesce(p.min_stock, 0) > 0
      left join public.warehouse_balances ws
        on ws.warehouse_id = w.id
       and ws.product_id = p.id
     where w.company_id = p_company_id
       and w.kind = 'main'
       and w.is_active is not false
       and coalesce(ws.quantity_on_hand, 0) <= p.min_stock
     order by coalesce(ws.quantity_on_hand, 0) asc
     limit 100
  loop
    if r.qty <= 0 then
      v_key := 'out_of_stock:' || r.id::text || ':' || r.warehouse_id::text || ':' || v_today;
      v_id := public.notify_company(
        p_company_id, 'out_of_stock', 'critical',
        'نفد من المخزون: ' || r.name || ' — ' || r.warehouse_name,
        'الرصيد صفر في «' || r.warehouse_name || '» — الحد الأدنى ' ||
          to_char(r.min_stock, 'FM999,999,990.####'),
        'inventory', r.id, v_key
      );
    else
      v_key := 'low_stock:' || r.id::text || ':' || r.warehouse_id::text || ':' || v_today;
      v_id := public.notify_company(
        p_company_id, 'low_stock', 'warning',
        'مخزون منخفض: ' || r.name || ' — ' || r.warehouse_name,
        'المتبقي ' || to_char(r.qty, 'FM999,999,990.####') || ' في «' || r.warehouse_name ||
          '» — الحد الأدنى ' || to_char(r.min_stock, 'FM999,999,990.####'),
        'inventory', r.id, v_key
      );
    end if;

    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end loop;

  -- (b) Confirmed invoices still unpaid after 30 days.
  select count(*), coalesce(sum(s.total - s.paid_amount), 0)
    into v_count, v_amount
    from public.sales s
   where s.company_id = p_company_id
     and s.status = 'confirmed'
     and s.payment_status <> 'paid'
     and s.total > s.paid_amount
     and s.sale_date < now() - interval '30 days';

  if v_count > 0 then
    v_key := 'unpaid_sales:' || v_today;
    v_id := public.notify_company(
      p_company_id,
      'unpaid_sales',
      'warning',
      'فواتير آجلة متأخرة',
      v_count::text || ' فاتورة بإجمالي ' ||
        to_char(v_amount, 'FM999,999,990.00') ||
        ' ج.م متأخرة أكثر من 30 يوم.',
      'sales',
      null,
      v_key
    );
    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end if;

  -- (c) Subscription ending within a week (a lifetime licence never expires).
  select c.name, c.subscribed_until, coalesce(c.is_lifetime, false)
    into v_name, v_until, v_lifetime
    from public.companies c
   where c.id = p_company_id;

  if not v_lifetime
     and v_until is not null
     and v_until <= now() + interval '7 days' then
    v_key := 'subscription_expiring:' || to_char(v_until, 'YYYY-MM-DD');
    v_id := public.notify_company(
      p_company_id,
      'subscription_expiring',
      'critical',
      'الاشتراك ينتهي قريباً',
      'ينتهي اشتراك ' || coalesce(v_name, 'الشركة') || ' في ' ||
        to_char(v_until at time zone 'Africa/Cairo', 'YYYY-MM-DD') || '.',
      'subscription',
      null,
      v_key
    );
    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end if;

  return v_created;
end;
$function$;

-- ===========================================================================
-- 7) التحقق
-- ===========================================================================

do $$
declare
  v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'apply_stock_movement' limit 1;

  if v_def not like '%Insufficient stock in warehouse%' then
    raise exception 'apply_stock_movement الجديدة مش متطبّقة';
  end if;
end $$;

-- الثابت: مجموع أرصدة المخازن الرئيسية = رصيد الفرع.
--
-- تنبيه مش إيقاف (قرار 19 ديسمبر): الدفتر هو مصدر الحقيقة، ومش بنعدّل
-- `inventory_balances` ولا الحركات عشان نوافق الميجريشن. أي فرق قديم بيطلع
-- في المخرجات بالاسم والرقمين، وبيتبعت في تقرير التشغيل.
do $$
declare
  v_bad int := 0;
  r record;
begin
  for r in
    with b as (
      select ib.company_id, ib.branch_id, ib.product_id, ib.quantity_on_hand as branch_qty
        from public.inventory_balances ib
    ), ws as (
      select sm.company_id, sm.branch_id, sm.product_id, sum(sm.quantity) as qty
        from public.stock_movements sm
        join public.warehouses w on w.id = sm.warehouse_id and w.kind = 'main'
       where sm.warehouse_id is not null
       group by sm.company_id, sm.branch_id, sm.product_id
    )
    select coalesce(c.name, '—')      as company,
           coalesce(br.name, '—')     as branch,
           coalesce(p.name, '—')      as product,
           coalesce(b.branch_qty, 0)  as branch_qty,
           coalesce(ws.qty, 0)        as warehouse_qty,
           coalesce(ws.qty, 0) - coalesce(b.branch_qty, 0) as diff
      from b
      full join ws
        on ws.company_id = b.company_id
       and ws.branch_id  = b.branch_id
       and ws.product_id = b.product_id
      left join public.companies c  on c.id  = coalesce(b.company_id, ws.company_id)
      left join public.branches  br on br.id = coalesce(b.branch_id, ws.branch_id)
      left join public.products  p  on p.id  = coalesce(b.product_id, ws.product_id)
     where coalesce(ws.qty, 0) <> coalesce(b.branch_qty, 0)
     order by abs(coalesce(ws.qty, 0) - coalesce(b.branch_qty, 0)) desc
     limit 50
  loop
    v_bad := v_bad + 1;
    raise notice 'فرق مخزون: % / % / % — رصيد الفرع % مقابل المخازن % (فرق %)',
      r.company, r.branch, r.product, r.branch_qty, r.warehouse_qty, r.diff;
  end loop;

  raise notice 'إجمالي الصفوف اللي فيها فرق (فرع، صنف): % — الفرق مش بيوقف الميجريشن.', v_bad;
end $$;

-- تأكيد إن الرصيد بقى بيتقرا من الـview ومفيش جدول رصيد تاني.
do $$
begin
  if exists (
    select 1 from information_schema.tables
     where table_schema = 'public' and table_name = 'warehouse_stock'
  ) then
    raise exception 'فيه جدول warehouse_stock — المفروض الرصيد كله من warehouse_balances';
  end if;

  if not exists (
    select 1 from information_schema.views
     where table_schema = 'public' and table_name = 'warehouse_balances'
  ) then
    raise exception 'warehouse_balances مش موجودة';
  end if;
end $$;

commit;
