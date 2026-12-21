-- 202612120030_live_sync_reports_and_sales.sql
--
-- نسخ مسحوبة من production بـpg_get_functiondef بتاريخ 2026-12-12 (بعد إصلاحات
-- التكلفة/الفترة/المخزن النهاردة). الهدف: الريبو يبقى مطابق للداتابيز، فأي
-- `create or replace` من الريبو ما يرجّعش نسخة قديمة.
--
-- تعديلين مقصودين على النسخ الحية (معلّمين في مكانهم):
--   1. `sales_uncollected_total`: بقت plpgsql وفيها فحص `is_company_member`
--      (كانت SQL وبدون أي فحص شركة — أي مستخدم مسجّل يقدر يقرا أرقام شركة تانية).
--   2. `report_low_stock`: بقت بترجّع أي صنف نشط رصيده صفر مهما كان min_stock
--      (كانت بتشترط min_stock > 0 فالأصناف اللي ملهاش حد طلب كانت بتختفي).
--
-- الباقي منسوخ بالحرف.


-- ==== public.report_profit_loss ====
CREATE OR REPLACE FUNCTION public.report_profit_loss(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(gross_revenue numeric, return_total numeric, net_revenue numeric, cost_of_goods_sold numeric, gross_profit numeric, operating_expenses numeric, salaries_expense numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with s as (
    select coalesce(sum(x.total), 0) as v
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (p_from is null or x.sale_date >= p_from)
       and (p_to   is null or x.sale_date <= p_to)
  ),
  r as (
    select coalesce(sum(x.total), 0) as v
      from public.sale_returns x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (p_from is null or x.return_date >= p_from::date)
       and (p_to   is null or x.return_date <= p_to::date)
  ),
  m as (
    -- التكلفة بتتفلتر بتاريخ المستند اللي أنتجها، مش بتاريخ الحركة:
    --   * حركة الفاتورة (بيع أو إلغاء بيع) → sales.sale_date
    --   * حركة مرتجع → sale_returns.return_date
    -- والمرتجع دايمًا بالسالب لأنه بيرجّع تكلفة للبضاعة.
    select coalesce(sum(t.v), 0) as v
      from (
        select case when x.movement_type = 'return_in'
                    then -(abs(x.quantity) * coalesce(x.unit_cost, 0))
                    else  (abs(x.quantity) * coalesce(x.unit_cost, 0))
               end as v
          from public.stock_movements x
          join public.sales sx
            on sx.company_id = x.company_id
           and sx.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type in ('sale_out', 'return_in')
           and x.reference_type = 'sale'
           and sx.status = 'confirmed'
           and (p_from is null or sx.sale_date >= p_from)
           and (p_to   is null or sx.sale_date <= p_to)

        union all

        select -(abs(x.quantity) * coalesce(x.unit_cost, 0)) as v
          from public.stock_movements x
          join public.sale_returns sr
            on sr.company_id = x.company_id
           and sr.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type = 'return_in'
           and x.reference_type = 'sale_return'
           and sr.status = 'confirmed'
           and (p_from is null or sr.return_date >= p_from::date)
           and (p_to   is null or sr.return_date <= p_to::date)
      ) t
  ),
  e as (
    select coalesce(sum(x.amount), 0) as v
      from public.expenses x
     where x.company_id = p_company_id
       and (p_from is null or x.expense_date >= p_from::date)
       and (p_to   is null or x.expense_date <= p_to::date)
  ),
  sal as (
    select coalesce(sum(
             coalesce(x.base_amount, 0)
             + coalesce(x.bonuses, 0)
             - coalesce(x.deductions, 0)
           ), 0) as v
      from public.employee_salaries x
     where x.company_id = p_company_id
       and (p_from is null or x.salary_month >= p_from::date)
       and (p_to   is null or x.salary_month <= p_to::date)
  )
  select s.v,
         r.v,
         s.v - r.v,
         m.v,
         (s.v - r.v) - m.v,
         e.v,
         sal.v
    from s, r, m, e, sal;
end;
$function$;


-- ==== public.report_product_profit ====
CREATE OR REPLACE FUNCTION public.report_product_profit(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(product_id uuid, quantity_sold numeric, revenue numeric, cost numeric, profit numeric, invoice_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with si as (
    -- الإيراد صافي: سطور البيع ناقص سطور المرتجعات المؤكدة في نفس الفترة.
    -- التكلفة تحت بتيجي من حركات المخزون (وفيها return_in بالسالب أصلاً)،
    -- فمفيش خصم مزدوج.
    select u.product_id,
           sum(u.qty)               as qty,
           sum(u.rev)               as rev,
           count(distinct u.sale_id) as inv
      from (
        select i.product_id,
               i.quantity   as qty,
               i.line_total as rev,
               i.sale_id    as sale_id
          from public.sale_items i
          join public.sales s on s.id = i.sale_id
         where s.company_id = p_company_id
           and s.status = 'confirmed'
           and (p_from is null or s.sale_date >= p_from)
           and (p_to   is null or s.sale_date <= p_to)

        union all

        select r.product_id,
               -r.quantity   as qty,
               -r.line_total as rev,
               null::uuid    as sale_id
          from public.sale_return_items r
          join public.sale_returns sr on sr.id = r.return_id
         where sr.company_id = p_company_id
           and sr.status = 'confirmed'
           and (p_from is null or sr.return_date >= p_from::date)
           and (p_to   is null or sr.return_date <= p_to::date)
      ) u
     group by u.product_id
  ),
  mv as (
    -- نفس أساس الإيراد: تاريخ المستند اللي أنتج الحركة.
    select t.product_id, sum(t.c) as c
      from (
        select x.product_id,
               case when x.movement_type = 'return_in'
                    then -(abs(x.quantity) * coalesce(x.unit_cost, 0))
                    else  (abs(x.quantity) * coalesce(x.unit_cost, 0))
               end as c
          from public.stock_movements x
          join public.sales sx
            on sx.company_id = x.company_id
           and sx.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type in ('sale_out', 'return_in')
           and x.reference_type = 'sale'
           and sx.status = 'confirmed'
           and (p_from is null or sx.sale_date >= p_from)
           and (p_to   is null or sx.sale_date <= p_to)

        union all

        select x.product_id,
               -(abs(x.quantity) * coalesce(x.unit_cost, 0)) as c
          from public.stock_movements x
          join public.sale_returns sr
            on sr.company_id = x.company_id
           and sr.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type = 'return_in'
           and x.reference_type = 'sale_return'
           and sr.status = 'confirmed'
           and (p_from is null or sr.return_date >= p_from::date)
           and (p_to   is null or sr.return_date <= p_to::date)
      ) t
     group by t.product_id
  )
  select coalesce(si.product_id, mv.product_id),
         coalesce(si.qty, 0),
         coalesce(si.rev, 0),
         coalesce(mv.c, 0),
         coalesce(si.rev, 0) - coalesce(mv.c, 0),
         coalesce(si.inv, 0)::integer
    from si
    full join mv on mv.product_id = si.product_id
   order by coalesce(si.rev, 0) - coalesce(mv.c, 0) desc;
end;
$function$;


-- ==== public.apply_sale_status_change ====
CREATE OR REPLACE FUNCTION public.apply_sale_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item      record;
  v_has_items boolean;
  v_factor    numeric;
  v_unit_cost numeric;
begin
  if new.status <> old.status then
    if old.status = 'draft' and new.status = 'confirmed' then
      select exists (select 1 from public.sale_items where sale_id = old.id) into v_has_items;
      if not v_has_items then
        raise exception 'Cannot confirm sale % without items', old.id using errcode = 'check_violation';
      end if;
      for v_item in select product_id, quantity, unit_price, unit_id from public.sale_items where sale_id = old.id loop
        v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);
        select coalesce(ib.average_cost, p.cost_price, 0) into v_unit_cost
          from public.products p
          left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = new.branch_id
         where p.id = v_item.product_id;
        if v_unit_cost is null then v_unit_cost := 0; end if;
        insert into public.stock_movements (company_id, branch_id, product_id, movement_type, quantity, unit_cost, reference_type, reference_id, created_by)
        values (new.company_id, new.branch_id, v_item.product_id, 'sale_out', -(v_item.quantity * v_factor), v_unit_cost, 'sale', new.id, auth.uid());
      end loop;
      new.confirmed_at := now();
      new.cancelled_at := null;
    elsif old.status = 'draft' and new.status = 'cancelled' then
      new.cancelled_at := now();
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      for v_item in select product_id, quantity, unit_price, unit_id from public.sale_items where sale_id = old.id loop
        v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);
        select coalesce(ib.average_cost, p.cost_price, 0) into v_unit_cost
          from public.products p
          left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = new.branch_id
         where p.id = v_item.product_id;
        if v_unit_cost is null then v_unit_cost := 0; end if;
        insert into public.stock_movements (company_id, branch_id, product_id, movement_type, quantity, unit_cost, reference_type, reference_id, created_by)
        values (new.company_id, new.branch_id, v_item.product_id, 'return_in', v_item.quantity * v_factor, v_unit_cost, 'sale', new.id, auth.uid());
      end loop;
      new.cancelled_at := now();
    else
      raise exception 'Invalid sale status transition: % -> %', old.status, new.status using errcode = 'check_violation';
    end if;
  else
    if old.status = 'draft' then
      new.total := new.subtotal - new.discount + new.tax_amount;
    elsif old.status = 'confirmed' then
      -- النسخة الأصلية: تمنع أي تعديل بعد التأكيد
      if (new.subtotal        is distinct from old.subtotal)
         or (new.discount      is distinct from old.discount)
         or (new.tax_amount    is distinct from old.tax_amount)
         or (new.total         is distinct from old.total)
         or (new.paid_amount   is distinct from old.paid_amount)
         or (new.branch_id     is distinct from old.branch_id)
         or (new.customer_id   is distinct from old.customer_id)
         or (new.sale_date     is distinct from old.sale_date)
         or (new.invoice_number is distinct from old.invoice_number)
      then
        raise exception 'Cannot modify a % sale except notes', old.status using errcode = 'check_violation';
      end if;
    else
      if (new.subtotal        is distinct from old.subtotal)
         or (new.discount      is distinct from old.discount)
         or (new.tax_amount    is distinct from old.tax_amount)
         or (new.total         is distinct from old.total)
         or (new.paid_amount   is distinct from old.paid_amount)
         or (new.branch_id     is distinct from old.branch_id)
         or (new.customer_id   is distinct from old.customer_id)
         or (new.sale_date     is distinct from old.sale_date)
         or (new.invoice_number is distinct from old.invoice_number)
      then
        raise exception 'Cannot modify a % sale except notes', old.status using errcode = 'check_violation';
      end if;
    end if;
  end if;

  if new.paid_amount <= 0 then
    new.payment_status := 'unpaid';
  elsif new.paid_amount >= new.total then
    new.payment_status := 'paid';
  else
    new.payment_status := 'partial';
  end if;

  return new;
end;
$function$;


-- ==== public.report_low_stock ====
CREATE OR REPLACE FUNCTION public.report_low_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid)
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
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  )
  select p.id,
         p.name,
         coalesce(b.qty, 0),
         coalesce(p.min_stock, 0),
         coalesce(p.min_stock, 0) - coalesce(b.qty, 0)
    from public.products p
    left join b on b.product_id = p.id
   where p.company_id = p_company_id
     and coalesce(p.is_active, true)
     and (
       -- صنف رصيده صفر يظهر دايماً، حتى لو مفيش له حد طلب
       coalesce(b.qty, 0) <= 0
       or (p.min_stock is not null and p.min_stock > 0
           and coalesce(b.qty, 0) <= p.min_stock)
     )
   order by coalesce(p.min_stock, 0) - coalesce(b.qty, 0) desc;
end;
$function$;


-- ==== public.sales_uncollected_total ====
CREATE OR REPLACE FUNCTION public.sales_uncollected_total(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_status text DEFAULT NULL::text, p_payment_status text DEFAULT NULL::text, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_customer_id uuid DEFAULT NULL::uuid, p_customer_ids uuid[] DEFAULT NULL::uuid[], p_invoice_search text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return (
  with scope as (
    select s.total, s.paid_amount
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
  )
  select jsonb_build_object(
           'uncollected_total', coalesce(sum(greatest(total - paid_amount, 0)), 0),
           'invoices_with_due', count(*) filter (where total - paid_amount > 0)
         )
    from scope
  );
end;
$function$;


-- ==== public.admin_list_warehouse_stock ====
CREATE OR REPLACE FUNCTION public.admin_list_warehouse_stock(p_company_id uuid, p_warehouse_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, unit_id uuid, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_kind text;
  v_branch_id uuid;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  select kind, branch_id into v_kind, v_branch_id
  from warehouses where id = p_warehouse_id and company_id = p_company_id;

  if v_kind = 'rep_custody' then
    return query
      select p.id, p.name, p.sku, p.default_unit_id, u.name, wb.quantity_on_hand
      from warehouse_balances wb
      join products p on p.id = wb.product_id and p.company_id = p_company_id
      left join units u on u.id = p.default_unit_id
      where wb.warehouse_id = p_warehouse_id
        and wb.company_id = p_company_id
        and wb.quantity_on_hand > 0
      order by p.name;
  else
    -- main or branch: use inventory_balances
    return query
      select p.id, p.name, p.sku, p.default_unit_id, u.name, ib.quantity_on_hand
      from inventory_balances ib
      join products p on p.id = ib.product_id and p.company_id = p_company_id
      left join units u on u.id = p.default_unit_id
      where ib.branch_id = v_branch_id
        and ib.company_id = p_company_id
        and ib.quantity_on_hand > 0
      order by p.name;
  end if;
end $function$
