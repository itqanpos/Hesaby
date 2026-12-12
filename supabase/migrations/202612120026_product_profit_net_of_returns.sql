-- 202612120026_product_profit_net_of_returns.sql
--
-- «الربح من كل منتج» كان بياخد الإيراد من سطور البيع بس، من غير ما يخصم
-- المرتجعات — فطلع 265 بينما «الأرباح والخسائر» 155 لنفس الشهر.
--
-- التعديل: الإيراد بقى صافي = sale_items.line_total ناقص sale_return_items.line_total
-- للمرتجعات المؤكدة داخل الفترة (return_date). التكلفة زي ما هي (حركات
-- المخزون وفيها return_in بالسالب)، فمفيش خصم مزدوج.
--
-- الخصومات على مستوى الفاتورة مش بتتوزّع على الأصناف (تخمين) — بتتفسّر في
-- عنوان التقرير: «قبل خصومات الفواتير».
--
-- مفيش تغيير في أي دالة تانية ولا في البيانات.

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
$$;

revoke all on function public.report_product_profit(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.report_product_profit(uuid, timestamptz, timestamptz) to authenticated;
