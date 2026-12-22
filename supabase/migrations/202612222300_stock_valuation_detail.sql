-- ============================================================================
-- 202612222300_stock_valuation_detail.sql
--
-- تقييم المخزون: فصل «في المخزن» عن «مع المناديب».
--
-- المشكلة: `stock_on_hand_by_product` بتحسب `branch_qty` و`custody_qty`
-- منفصلين جوّاها، وبعدين بتجمعهم في `quantity_on_hand` قبل ما ترجّع.
-- فالتقرير بيوري رقم واحد مدموج، والمستخدم مش قادر يعرف قد إيه في المخزن
-- وقد إيه مع المناديب.
--
-- الحل:
--   1. `stock_valuation_detail` — **التطبيق الوحيد للحساب**، بيرجّع التفصيل.
--      الحساب منقول بالحرف من `stock_on_hand_by_product` الحالية.
--   2. `stock_on_hand_by_product` بقت **غلاف رفيع** فوقها بنفس التوقيع
--      ونفس الـreturn type — `create or replace` من غير أي `drop`، فمفيش
--      لحظة تكون فيها الدالة مش موجودة، والـgrants بتفضل زي ما هي.
--   3. `report_stock_valuation` **ما اتلمستش**: بتنادي الغلاف، فالرقم زي ما هو.
--
-- مفيش أي تغيير في الأرقام: `warehouse_qty + custody_qty = quantity_on_hand`
-- لكل صف، والبلوك الأخير بيتأكد من ده على الداتا الحقيقية.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1) التفصيل — التطبيق الوحيد
-- ---------------------------------------------------------------------------
create or replace function public.stock_valuation_detail(
  p_company_id uuid,
  p_branch_id uuid default null
)
returns table(
  product_id uuid,
  warehouse_qty numeric,
  custody_qty numeric,
  quantity_on_hand numeric,
  average_cost numeric,
  stock_value numeric
)
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with branch as (
    select x.product_id,
           sum(x.quantity_on_hand)                                as qty,
           sum(x.quantity_on_hand * coalesce(x.average_cost, 0))  as val
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  -- مخزون العهد: كل حركة على مخزن نوعه rep_custody. الموجب = بضاعة مع المندوب.
  custody as (
    select sm.product_id,
           sum(sm.quantity) as qty
      from public.stock_movements sm
      join public.warehouses w on w.id = sm.warehouse_id
     where sm.company_id = p_company_id
       and w.kind = 'rep_custody'
       and (p_branch_id is null or w.branch_id = p_branch_id)
     group by sm.product_id
  ),
  merged as (
    select coalesce(b.product_id, c.product_id) as product_id,
           coalesce(b.qty, 0)                   as branch_qty,
           coalesce(b.val, 0)                   as branch_val,
           coalesce(c.qty, 0)                   as custody_qty
      from branch b
      full join custody c on c.product_id = b.product_id
  )
  select m.product_id,
         m.branch_qty                 as warehouse_qty,
         m.custody_qty                as custody_qty,
         m.branch_qty + m.custody_qty as quantity_on_hand,
         case when m.branch_qty > 0
              then m.branch_val / m.branch_qty
              else coalesce(p.cost_price, 0)
         end                          as average_cost,
         m.branch_val
           + m.custody_qty * case when m.branch_qty > 0
                                  then m.branch_val / m.branch_qty
                                  else coalesce(p.cost_price, 0)
                             end  as stock_value
    from merged m
    left join public.products p on p.id = m.product_id
   where m.branch_qty + m.custody_qty > 0;
end;
$function$;

comment on function public.stock_valuation_detail(uuid, uuid) is
  'تقييم المخزون بالتفصيل: كمية المخزن وكمية عهدة المناديب والإجمالي. التطبيق الوحيد للحساب.';

revoke all on function public.stock_valuation_detail(uuid, uuid) from public, anon;
grant execute on function public.stock_valuation_detail(uuid, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2) الغلاف — نفس التوقيع ونفس الـreturn type، فمفيش كود بيتأثر
-- ---------------------------------------------------------------------------
create or replace function public.stock_on_hand_by_product(
  p_company_id uuid,
  p_branch_id uuid default null
)
returns table(
  product_id uuid,
  quantity_on_hand numeric,
  average_cost numeric,
  stock_value numeric
)
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  -- الحساب كله في `stock_valuation_detail`؛ هنا بنسقط التفصيل ونرجّع
  -- الأعمدة الأربعة القديمة بالحرف، فاللي بينادي الدالة دي مش بيحس بحاجة.
  return query
  select d.product_id,
         d.quantity_on_hand,
         d.average_cost,
         d.stock_value
    from public.stock_valuation_detail(p_company_id, p_branch_id) d;
end;
$function$;

revoke all on function public.stock_on_hand_by_product(uuid, uuid) from public, anon;
grant execute on function public.stock_on_hand_by_product(uuid, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3) التحقق
-- ---------------------------------------------------------------------------
do $verify$
declare
  v_def     text;
  v_comp    uuid;
  v_bad     integer;
  v_member  uuid;
  v_checked integer := 0;
  v_skipped integer := 0;
begin
  -- 3.1 الدالة الجديدة موجودة وبترجّع التفصيل.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'stock_valuation_detail'
   limit 1;

  if v_def is null then
    raise exception 'stock_valuation_detail مش موجودة';
  end if;
  if position('warehouse_qty' in v_def) = 0 or position('custody_qty' in v_def) = 0 then
    raise exception 'الدالة الجديدة مش بترجّع التفصيل';
  end if;

  -- 3.2 الغلاف بقى بينادي الدالة الجديدة، ومش فيه حساب مكرر جواه.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'stock_on_hand_by_product'
   limit 1;

  if v_def is null then
    raise exception 'stock_on_hand_by_product اختفت';
  end if;
  if position('stock_valuation_detail' in v_def) = 0 then
    raise exception 'الغلاف لسه مش بينادي stock_valuation_detail';
  end if;
  if position('inventory_balances' in v_def) <> 0 then
    raise exception 'الغلاف لسه فيه حساب مكرر — لازم يكون غلاف رفيع بس';
  end if;

  -- 3.3 على الداتا الحقيقية: الغلاف ضد التفصيل — الدالتين الحقيقيتين،
  --     مش نسخة تانية من الحساب. لو الحساب فيه غلط، النسختين هيغلطوا مع بعض
  --     والفحص هيمرّ — فالفحص لازم يقارن التنفيذين مش يعيد كتابة الـCTE.
  --
  --     النداء محتاج مستخدم: الدالتين بترفض جلسة من غير JWT. فبنحط claims
  --     من عضو نشط في نفس الشركة. الشركات اللي مالهاش عضو نشط بتترجع صفر
  --     صفوف أصلًا، فبتتخطى — وبنعدّها في التقرير.
  for v_comp in select c.id from public.companies c order by c.id loop
    select user_id into v_member
      from public.company_members
     where company_id = v_comp and is_active
     order by user_id
     limit 1;

    if v_member is null then
      v_skipped := v_skipped + 1;
      continue;
    end if;

    perform set_config(
      'request.jwt.claims',
      json_build_object('sub', v_member, 'role', 'authenticated')::text,
      true
    );

    select count(*) into v_bad
      from public.stock_on_hand_by_product(v_comp, null) w
      full join public.stock_valuation_detail(v_comp, null) d using (product_id)
     where w.product_id is null
        or d.product_id is null
        or w.quantity_on_hand is distinct from d.quantity_on_hand
        or w.average_cost     is distinct from d.average_cost
        or w.stock_value      is distinct from d.stock_value;

    if v_bad > 0 then
      raise exception 'شركة %: % صف الغلاف والتفصيل مختلفين فيه', v_comp, v_bad;
    end if;

    select count(*) into v_bad
      from public.stock_valuation_detail(v_comp, null) d
     where d.warehouse_qty + d.custody_qty <> d.quantity_on_hand;

    if v_bad > 0 then
      raise exception 'شركة %: % صف فيهم المجموع مش مطابق للإجمالي', v_comp, v_bad;
    end if;

    v_checked := v_checked + 1;
  end loop;

  -- نسيت claims الجلسة بعد الفحص عشان ما تأثرش على أي حاجة بعدها.
  perform set_config('request.jwt.claims', '', true);

  raise notice 'تم: stock_valuation_detail هي التطبيق الوحيد. شركات اتفحصت: % · اتخطت (مفيش عضو نشط): %',
    v_checked, v_skipped;
end
$verify$;
