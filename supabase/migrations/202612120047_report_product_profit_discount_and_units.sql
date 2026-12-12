-- ============================================================================
-- 202612120047_report_product_profit_discount_and_units.sql
--
-- تعديل واحد على `report_product_profit`، لسببين ظهروا في أرقام حقيقية:
--
-- 1) توحيد تعريف الإيراد.
--    `report_profit_loss` بيجمع `sales.total` (بعد خصم الفاتورة)،
--    و`report_product_profit` كان بيجمع `sale_items.line_total` (قبل الخصم).
--    يعني مجموع إيراد المنتجات أكبر من صافي الإيراد بقيمة الخصم، والاتنين
--    بيتقروا جنب بعض على نفس الشاشة. بقى الخصم بيتوزّع على السطور بالنسبة،
--    فمجموع سطور المنتجات = `sales.total` بالظبط.
--
-- 2) وحدة الكمية.
--    `quantity_sold` كان مجموع `sale_items.quantity` — يعني بوحدة البيع —
--    بينما `cost` جاي من حركات المخزون **بالوحدة الأساسية**. في الأصناف اللي
--    بتتباع بكرتونة (معامل 20) الصف كان بيقول «اتباع 1» و«التكلفة بتاعة 20».
--    الكمية بقت بتتحوّل للوحدة الأساسية بمعامل `product_units.conversion_factor`
--    (والمعتاد 1 لو مفيش معامل مسجّل)، فتبقى الكمية والتكلفة بنفس الوحدة.
--
-- مفيش تغيير في التوقيع ولا في الصلاحيات ولا في التكلفة. `report_profit_loss`
-- **مش بتتلمس** — مفيش فيها أي تغيير مطلوب.
--
-- ملاحظة: فحص الإنتاج طلع صفر فواتير مؤكدة من غير حركة مخزون (من 5,576)،
-- فمفيش حاجة اسمها تكلفة صفر، ومفيش مسار تكلفة بديل مطلوب.
-- ============================================================================

begin;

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
    -- الكمية بتتحوّل للوحدة الأساسية بمعامل التحويل بتاع وحدة السطر.
    -- التكلفة بتيجي من حركات المخزون بالوحدة الأساسية، فلو سطر البيع اتكتب
    -- بكرتونة (معامل 20) والعمود يفضل بوحدة البيع، العميل يقرا «اتباع 1»
    -- و«التكلفة بتاعة 20» في نفس الصف. بعد التحويل الاتنين بنفس الوحدة.
    --
    -- والإيراد بيخصم منه نصيب السطر من خصم الفاتورة، عشان مجموع سطور
    -- المنتجات يساوي `sales.total` — وهو الإيراد اللي بيتعرض في «الأرباح
    -- والخسائر» و«ملخص المبيعات».
    select i.product_id,
           i.quantity * coalesce(pu.conversion_factor, 1) as qty,
           i.line_total - coalesce(
             i.line_total * coalesce(s.discount, 0)
             / nullif(sum(i.line_total) over (partition by s.id), 0), 0) as rev,
           i.sale_id as sale_id
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
      left join public.product_units pu
             on pu.product_id = i.product_id
            and pu.unit_id = i.unit_id
            and pu.company_id = i.company_id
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

        -- نفس التحويل على المرتجعات، وإلا المرتجع يخصم كمية بوحدة تانية.
        select r.product_id,
               -(r.quantity * coalesce(pu.conversion_factor, 1)) as qty,
               -r.line_total as rev,
               null::uuid    as sale_id
          from public.sale_return_items r
          join public.sale_returns sr on sr.id = r.return_id
          left join public.product_units pu
                 on pu.product_id = r.product_id
                and pu.unit_id = r.unit_id
                and pu.company_id = r.company_id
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
-- تحقّق بعد التنفيذ (قراءة فقط) — شركة الاختبار، ديسمبر 2026:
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
-- المتوقع: products_revenue = net_revenue (صافي الإيرادات) بالظبط.
-- والكمية في تقرير المنتجات بقت بالوحدة الأساسية، زي التكلفة.
-- ============================================================================
