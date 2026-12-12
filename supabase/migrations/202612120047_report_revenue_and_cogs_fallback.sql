-- ============================================================================
-- 202612120047_report_revenue_and_cogs_fallback.sql
--
-- حاجتين في تقارير الأرباح، الاتنين بيعالجوا أرقام غلط ظاهرة لصاحب المحل:
--
-- 1) توحيد تعريف الإيراد.
--    `report_profit_loss` بيجمع `sales.total` (بعد خصم الفاتورة)،
--    و`report_product_profit` كان بيجمع `sale_items.line_total` (قبل الخصم).
--    يعني مجموع إيراد المنتجات أكبر من صافي الإيراد بالخصم، والاتنين بيتقروا
--    جنب بعض. دلوقتي خصم الفاتورة بيتوزّع على سطورها بالنسبة، فيبقى
--    مجموع سطور المنتجات = `sales.total` بالظبط.
--
-- 2) حماية التكلفة من الفواتير اللي مالهاش حركة مخزون.
--    التكلفة بتتجاب من `stock_movements`، فأي فاتورة مؤكدة من غير حركة
--    `sale_out` كانت بتطلع بتكلفة صفر — يعني ربحها = إيرادها كامل، وده
--    بيضخّم الربح من غير أي رسالة خطأ. بقى فيه مسار بديل: تكلفة السطر من
--    `sale_items.unit_cost` (المثبّت وقت البيع)، وإلا `products.cost_price`.
--    المسار ده بيشتغل **بس** للفواتير اللي مالهاش أي حركة مخزون، فمفيش
--    حساب مزدوج.
--
-- الاتنين مكتوبين من التعريف الحي على الإنتاج (`pg_get_functiondef`)، ومفيش
-- تغيير في أي منطق تاني ولا في التوقيع ولا في الصلاحيات.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.report_profit_loss(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(gross_revenue numeric, return_total numeric, net_revenue numeric, cost_of_goods_sold numeric, gross_profit numeric, operating_expenses numeric, salaries_expense numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz        text;
  v_from_date date;
  v_to_date   date;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_date := case when p_from is null then null else (p_from at time zone v_tz)::date end;
  v_to_date   := case when p_to   is null then null else (p_to   at time zone v_tz)::date end;

  return query
  with s as (
    select coalesce(sum(x.total), 0) as v
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (v_from_date is null or x.sale_date >= v_from_date)
       and (v_to_date   is null or x.sale_date <= v_to_date)
  ),
  r as (
    select coalesce(sum(x.total), 0) as v
      from public.sale_returns x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (v_from_date is null or x.return_date >= v_from_date)
       and (v_to_date   is null or x.return_date <= v_to_date)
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
           and (v_from_date is null or sx.sale_date >= v_from_date)
           and (v_to_date   is null or sx.sale_date <= v_to_date)

        union all

        -- فاتورة مؤكدة من غير أي حركة مخزون مربوطة بيها: التكلفة كانت بتطلع
        -- صفر، يعني ربحها = إيرادها كامل. التكلفة بتيجي من سطر البيع نفسه:
        -- unit_cost المثبّت وقت البيع، وإلا cost_price الحالي للصنف.
        select i.quantity * coalesce(nullif(i.unit_cost, 0), pr.cost_price, 0) as v
          from public.sale_items i
          join public.sales sx on sx.id = i.sale_id
          join public.products pr on pr.id = i.product_id
         where sx.company_id = p_company_id
           and sx.status = 'confirmed'
           and (v_from_date is null or sx.sale_date >= v_from_date)
           and (v_to_date   is null or sx.sale_date <= v_to_date)
           and not exists (
                 select 1
                   from public.stock_movements x2
                  where x2.reference_type = 'sale'
                    and x2.reference_id::text = sx.id::text
                    and x2.movement_type in ('sale_out', 'return_in'))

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
           and (v_from_date is null or sr.return_date >= v_from_date)
           and (v_to_date   is null or sr.return_date <= v_to_date)
      ) t
  ),
  e as (
    select coalesce(sum(x.amount), 0) as v
      from public.expenses x
     where x.company_id = p_company_id
       and (v_from_date is null or x.expense_date >= v_from_date)
       and (v_to_date   is null or x.expense_date <= v_to_date)
  ),
  sal as (
    select coalesce(sum(
             coalesce(x.base_amount, 0)
             + coalesce(x.bonuses, 0)
             - coalesce(x.deductions, 0)
           ), 0) as v
      from public.employee_salaries x
     where x.company_id = p_company_id
       and (v_from_date is null or x.salary_month >= v_from_date)
       and (v_to_date   is null or x.salary_month <= v_to_date)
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
$function$


CREATE OR REPLACE FUNCTION public.report_product_profit(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(product_id uuid, quantity_sold numeric, revenue numeric, cost numeric, profit numeric, invoice_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz        text;
  v_from_date date;
  v_to_date   date;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');

  v_from_date := case when p_from is null then null else (p_from at time zone v_tz)::date end;
  v_to_date   := case when p_to   is null then null else (p_to   at time zone v_tz)::date end;

  return query
  with sl as (
    -- إيراد السطر بعد نصيبه من خصم الفاتورة. الإيراد الرسمي في باقي التقارير
    -- هو sales.total (بعد الخصم)، فلازم مجموع سطور المنتجات يساويه — وإلا
    -- «الربح من كل منتج» يطلع أكبر من «الأرباح والخسائر» بالخصم.
    select i.product_id,
           i.quantity as qty,
           i.line_total - coalesce(
             i.line_total * coalesce(s.discount, 0)
             / nullif(sum(i.line_total) over (partition by s.id), 0), 0) as rev,
           i.sale_id as sale_id
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
       and (v_from_date is null or s.sale_date >= v_from_date)
       and (v_to_date   is null or s.sale_date <= v_to_date)
  ),
  si as (
    -- الإيراد صافي: سطور البيع (بعد الخصم) ناقص سطور المرتجعات المؤكدة.
    -- التكلفة تحت بتيجي من حركات المخزون (وفيها return_in بالسالب أصلاً)،
    -- فمفيش خصم مزدوج.
    select u.product_id,
           sum(u.qty)               as qty,
           sum(u.rev)               as rev,
           count(distinct u.sale_id) as inv
      from (
        select sl.product_id, sl.qty, sl.rev, sl.sale_id
          from sl

        union all

        select r.product_id,
               -r.quantity   as qty,
               -r.line_total as rev,
               null::uuid    as sale_id
          from public.sale_return_items r
          join public.sale_returns sr on sr.id = r.return_id
         where sr.company_id = p_company_id
           and sr.status = 'confirmed'
           and (v_from_date is null or sr.return_date >= v_from_date)
           and (v_to_date   is null or sr.return_date <= v_to_date)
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
           and (v_from_date is null or sx.sale_date >= v_from_date)
           and (v_to_date   is null or sx.sale_date <= v_to_date)

        union all

        -- فاتورة مؤكدة من غير حركة مخزون: التكلفة من سطر البيع نفسه بدل صفر.
        select i.product_id,
               i.quantity * coalesce(nullif(i.unit_cost, 0), pr.cost_price, 0) as c
          from public.sale_items i
          join public.sales sx on sx.id = i.sale_id
          join public.products pr on pr.id = i.product_id
         where sx.company_id = p_company_id
           and sx.status = 'confirmed'
           and (v_from_date is null or sx.sale_date >= v_from_date)
           and (v_to_date   is null or sx.sale_date <= v_to_date)
           and not exists (
                 select 1
                   from public.stock_movements x2
                  where x2.reference_type = 'sale'
                    and x2.reference_id::text = sx.id::text
                    and x2.movement_type in ('sale_out', 'return_in'))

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
           and (v_from_date is null or sr.return_date >= v_from_date)
           and (v_to_date   is null or sr.return_date <= v_to_date)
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
$function$

commit;

-- ============================================================================
-- تحقّق بعد التنفيذ (قراءة فقط). على شركة الاختبار، ديسمبر 2026:
--
--   select * from public.report_profit_loss(
--     'c1e86976-6aa6-4878-bc82-5dbae0633848'::uuid,
--     '2026-12-01'::timestamptz, now());
--
--   select sum(revenue) as products_revenue,
--          sum(cost)    as products_cost,
--          sum(profit)  as products_profit
--     from public.report_product_profit(
--       'c1e86976-6aa6-4878-bc82-5dbae0633848'::uuid,
--       '2026-12-01'::timestamptz, now());
--
-- المتوقع: products_revenue = net_revenue (صافي الإيرادات) في تقرير الأرباح
-- والخسائر، والفرق صفر. أي فرق متبقي معناه سطر بيع لمنتج مش موجود في
-- products (حذف صنف) — يستحق فحص.
-- ============================================================================
