-- ============================================================================
-- 202612253400_stock_count_item_cost.sql
--
-- **عيب حقيقي (المحاسب، ٢٥ ديسمبر):** حركة الجرد بتتكتب بـ`unit_cost` فاضي،
-- فقيمة الفرق في الجرد مش معروفة في القاعدة. التكلفة اللي طلعت صح في اليومية
-- كانت بالصدفة: تريجر `set_stock_movement_cost_from_average` بيملّي التكلفة
-- لحركات البيع والمرتجع بس، وبيرجع قبل ما يلمس أي `movement_type` تاني —
-- فحركة التسوية (`adjustment_in/out`) بتاخد اللي اتبعتلها، وهو NULL.
--
-- التغيير:
--   1) عمود `stock_count_items.unit_cost` — لقطة تكلفة البند وقت التأكيد.
--   2) `confirm_stock_count_session` بتملّيه من متوسط تكلفة الفرع، وإلا من
--      سعر تكلفة الصنف، وبتنقله لحركة المخزون.
--
-- **الأولوية:** الجرد هو اللي بيحدد التكلفة. المتوسط مش بيتدخل في حركات
-- التسوية أصلًا (التريجر بيرجع قبل ما يلمس `unit_cost`)، فمفيش تعارض بين
-- الاثنين. ومصدر الرقم هو المتوسط لو موجود وأكبر من صفر، وإلا سعر الصنف.
--
-- `inventory_balances.average_cost` عمود NOT NULL افتراضي 0، فـ`coalesce`
-- لوحده بياخد الصفر دايمًا ومايوصلش لسعر الصنف — عشان كده `nullif(..., 0)`.
--
-- مفيش أي رقم في اليومية بيتغيّر هنا: الترحيل هو الميجريشن اللي بعده.
-- ============================================================================

begin;

alter table public.stock_count_items
  add column if not exists unit_cost numeric(15,4);

comment on column public.stock_count_items.unit_cost is
  'تكلفة الوحدة وقت تأكيد الجرد: coalesce(nullif(inventory_balances.average_cost,0), products.cost_price, 0). بتتحفظ عشان قيمة الفرق تبقى معروفة للمراجعة وللترحيل.';

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'stock_count_items_unit_cost_not_negative'
       and conrelid = 'public.stock_count_items'::regclass
  ) then
    alter table public.stock_count_items
      add constraint stock_count_items_unit_cost_not_negative
      check (unit_cost is null or unit_cost >= 0);
  end if;
end;
$$;

create or replace function public.confirm_stock_count_session(p_session_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  v_company_id  uuid;
  v_branch_id   uuid;
  v_status      text;
  v_item        record;
  v_variance    numeric;
  v_movement    text;
  v_count       integer := 0;
  v_created_by  uuid := auth.uid();
begin
  -- ✅ الإصلاح: إضافة FOR UPDATE لقفل الصف ومنع التزامن
  select company_id, branch_id, status
    into v_company_id, v_branch_id, v_status
  from public.stock_count_sessions
  where id = p_session_id
  for update;

  if v_company_id is null then
    raise exception 'Not found: stock_count_session %', p_session_id
      using errcode = 'P0002';
  end if;

  if public.is_company_member(v_company_id) is distinct from true then
    raise exception 'Permission denied: not a member'
      using errcode = '42501';
  end if;

  if public.has_permission(v_company_id, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'Validation failed: session is %, not draft', v_status
      using errcode = '22023';
  end if;

  -- تكلفة البنود المحدودة: متوسط تكلفة الفرع، وإلا سعر تكلفة الصنف.
  -- بتتحسب قبل الحركات، عشان الرقم يكون تقييم المخزون **قبل** التسوية.
  update public.stock_count_items sci
     set unit_cost = coalesce(nullif(ib.average_cost, 0), p.cost_price, 0),
         updated_at = now()
    from public.products p
    left join public.inventory_balances ib
      on ib.company_id = v_company_id
     and ib.branch_id = v_branch_id
     and ib.product_id = p.id
   where sci.session_id = p_session_id
     and sci.product_id = p.id
     and sci.actual_quantity is not null;

  for v_item in
    select
      sci.id,
      sci.product_id,
      sci.unit_id,
      sci.expected_quantity,
      sci.actual_quantity,
      sci.unit_cost
    from public.stock_count_items sci
    where sci.session_id = p_session_id
      and sci.actual_quantity is not null
  loop
    v_variance := v_item.actual_quantity - v_item.expected_quantity;
    if v_variance = 0 then
      continue;
    end if;

    v_movement := case
      when v_variance > 0 then 'adjustment_in'
      else 'adjustment_out'
    end;

    insert into public.stock_movements (
      company_id, branch_id, product_id,
      movement_type, quantity, unit_id,
      reference_type, reference_id,
      notes, created_by, unit_cost
    ) values (
      v_company_id,
      v_branch_id,
      v_item.product_id,
      v_movement,
      v_variance,
      v_item.unit_id,
      'stock_count',
      p_session_id,
      'تسوية جرد',
      v_created_by,
      v_item.unit_cost
    );

    v_count := v_count + 1;
  end loop;

  update public.stock_count_sessions
  set status = 'confirmed',
      confirmed_at = now(),
      updated_at = now()
  where id = p_session_id;

  return v_count;
end;
$function$;

commit;
