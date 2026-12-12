-- 202612120022_report_cost_follows_sale_date.sql
--
-- المشكلة: تقرير الأرباح والخسائر وتقرير الربح من كل منتج بياخدوا الإيراد من
-- الفواتير المؤكدة بفلتر sales.sale_date، لكن التكلفة من stock_movements
-- بفلتر stock_movements.created_at. لما الفاتورة وحركتها بتتكتب في وقتين
-- مختلفين (أو حركة قديمة بتتصلح بعدين)، التكلفة بتقع في فترة والإيراد في
-- فترة تانية — فبيطلع إيراد 770 وتكلفة 154,390 في نفس الشهر.
--
-- الإصلاح: التكلفة تتنسب للفاتورة. كل حركة sale_out/return_in بتتربط بفاتورتها
-- (reference_type='sale' and reference_id = sales.id) وبتتفلتر بـsales.sale_date
-- زي الإيراد بالظبط. بعد كده الإيراد والتكلفة على نفس الأساس دائمًا.
--
-- مفيش أي تغيير في البيانات — إعادة تعريف الدالتين بس.

-- ----------------------------------------------------------------------------
-- 1) تقرير الأرباح والخسائر
-- ----------------------------------------------------------------------------
create or replace function public.report_profit_loss(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to   timestamptz default null
)
returns table (
  gross_revenue       numeric,
  return_total        numeric,
  net_revenue         numeric,
  cost_of_goods_sold  numeric,
  gross_profit        numeric,
  operating_expenses  numeric,
  salaries_expense    numeric
)
language plpgsql
security definer
set search_path = public
as $$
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
           and x.reference_type in ('sale_return', 'sale_returns', 'return')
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
$$;

revoke all on function public.report_profit_loss(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.report_profit_loss(uuid, timestamptz, timestamptz) to authenticated;

-- ----------------------------------------------------------------------------
-- 2) الربح من كل منتج
-- ----------------------------------------------------------------------------
create or replace function public.report_product_profit(
  p_company_id uuid,
  p_from timestamptz default null,
  p_to   timestamptz default null
)
returns table (
  product_id     uuid,
  quantity_sold  numeric,
  revenue        numeric,
  cost           numeric,
  profit         numeric,
  invoice_count  integer
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with si as (
    select i.product_id,
           sum(i.quantity)             as qty,
           sum(i.line_total)           as rev,
           count(distinct i.sale_id)   as inv
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
       and (p_from is null or s.sale_date >= p_from)
       and (p_to   is null or s.sale_date <= p_to)
     group by i.product_id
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
           and x.reference_type in ('sale_return', 'sale_returns', 'return')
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
$$;

revoke all on function public.report_product_profit(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.report_product_profit(uuid, timestamptz, timestamptz) to authenticated;
