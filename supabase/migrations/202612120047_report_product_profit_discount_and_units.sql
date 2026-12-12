-- ============================================================================
-- 202612120047_report_product_profit_discount_and_units.sql
--
-- تعديل واحد على `report_product_profit`، لتلات حاجات ظهرت في أرقام حقيقية:
--
-- 1) توحيد تعريف الإيراد.
--    `report_profit_loss` بيجمع `sales.total` (بعد خصم الفاتورة)، والدالة دي
--    كانت بتجمع `sale_items.line_total` (قبل الخصم). بقى نصيب كل سطر من خصم
--    فاتورته بيتخصم منه، فمجموع سطور المنتجات = `sales.total` بالظبط.
--
-- 2) المرتجع بيخصم بنسبة فاتورته الأصلية.
--    لو الفاتورة الأصلية عليها خصم، خصم `r.line_total` كامل كان بيخلّي صافي
--    إيراد المنتجات أعلى من صافي إيراد الأرباح والخسائر. النسبة بتتحسب من
--    سطر البيع الأصلي عبر `sale_return_items.sale_item_id`، ومحسوبة على كل
--    فترات الشركة لأن المرتجع ممكن يكون على فاتورة قديمة.
--
-- 3) الكمية بقت بالوحدة الأساسية.
--    `quantity_sold` كان `sum(sale_items.quantity)` — بوحدة البيع — والتكلفة
--    بالوحدة الأساسية. صنف اتباع 3 كيلو + 1 علبة كان بيطلع «اتباع 4»، وده
--    رقم مالوش معنى. بقى `quantity × product_units.conversion_factor` (و1 لو
--    مفيش معامل مسجّل)، والمرتجعات كمان.
--
-- مفيش تغيير في التوقيع ولا الصلاحيات ولا في حساب التكلفة. `report_profit_loss`
-- **مش بتتلمس**.
--
-- الأعمدة المستخدمة كلها من تعريفات المستودع الأصلية:
--   sale_items(company_id, sale_id, product_id, unit_id, quantity, line_total)
--   sale_return_items(company_id, return_id, sale_item_id, product_id, unit_id,
--                     quantity, line_total)
--   product_units(product_id, unit_id, conversion_factor)
-- والـjoin على `product_units` بـ(product_id, unit_id) بس، من غير `company_id`،
-- عشان ما نعتمدش على عمود مش مضمون في الإنتاج.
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
  -- نسبة الإيراد الصافي لكل سطر بيع: بعد نصيبه من خصم فاتورته.
  -- بتتحسب على كل فترات الشركة (مش الفترة المختارة) لأن المرتجع في الشهر ده
  -- ممكن يكون على فاتورة من شهر فات، ولازم يخصم بنفس نسبة فاتورته الأصلية.
  with disc as (
    select i.id as sale_item_id,
           i.line_total as gross_rev,
           i.line_total - coalesce(
             i.line_total * coalesce(s.discount, 0)
             / nullif(sum(i.line_total) over (partition by s.id), 0), 0) as net_rev
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
       -- الصفوف اللي محتاجينها بس: سطور فواتير الفترة، + سطور الفواتير اللي
       -- عليها مرتجع في الفترة (عشان المرتجع ياخد نسبة فاتورته الأصلية).
       -- من غير الشرط ده الـCTE بتحسب كل سطر بيع في تاريخ الشركة مع كل
       -- استدعاء، والتقرير بيزحف على أي شركة قديمة.
       and (
             (
               (v_from_date is null or s.sale_date >= v_from_date)
               and (v_to_date is null or s.sale_date <= v_to_date)
             )
             or exists (
               -- الفلتر على مستوى **الفاتورة** مش السطر: لو فاتورة برّه
               -- الفترة عليها مرتجع في الفترة على سطر واحد، لازم كل سطورها
               -- تدخل مع بعض. وإلا الـwindow بتجمع سطر واحد بس، ونصيب
               -- السطر من الخصم يطلع أكبر من الحقيقي.
               select 1
                 from public.sale_return_items r2
                 join public.sale_returns sr2 on sr2.id = r2.return_id
                 join public.sale_items i2 on i2.id = r2.sale_item_id
                where i2.sale_id = s.id
                  and sr2.company_id = p_company_id
                  and sr2.status = 'confirmed'
                  and (v_from_date is null or sr2.return_date >= v_from_date)
                  and (v_to_date   is null or sr2.return_date <= v_to_date)
             )
           )
  ),
  sl as (
    -- الكمية بتتحوّل للوحدة الأساسية بمعامل التحويل بتاع وحدة السطر، عشان
    -- تبقى بنفس أساس التكلفة (حركات المخزون بالوحدة الأساسية). من غير كده
    -- صنف اتباع 3 كيلو + 1 علبة كان بيطلع «اتباع 4» وده رقم مالوش معنى.
    select i.product_id,
           i.quantity * coalesce(pu.conversion_factor, 1) as qty,
           d.net_rev as rev,
           i.sale_id as sale_id
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
      join disc d on d.sale_item_id = i.id
      left join public.product_units pu
             on pu.product_id = i.product_id
            and pu.unit_id = i.unit_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
       and (v_from_date is null or s.sale_date >= v_from_date)
       and (v_to_date   is null or s.sale_date <= v_to_date)
  ),
  si as (
    -- الإيراد صافي: سطور البيع (بعد الخصم) ناقص سطور المرتجعات المؤكدة —
    -- والمرتجع بيخصم بنسبة فاتورته الأصلية، مش بسعره الإجمالي، وإلا صافي
    -- إيراد المنتجات يطلع أعلى من صافي إيراد الأرباح والخسائر.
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

        -- نفس تحويل الوحدة، ونفس نسبة خصم الفاتورة الأصلية.
        select r.product_id,
               -(r.quantity * coalesce(pu.conversion_factor, 1)) as qty,
               -(case when d.gross_rev is null or d.gross_rev = 0
                      then r.line_total
                      else r.line_total * (d.net_rev / d.gross_rev)
                 end) as rev,
               null::uuid    as sale_id
          from public.sale_return_items r
          join public.sale_returns sr on sr.id = r.return_id
          left join disc d on d.sale_item_id = r.sale_item_id
          left join public.product_units pu
                 on pu.product_id = r.product_id
                and pu.unit_id = r.unit_id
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
$function$;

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
-- لو فيه فرق صغير، سببه مرتجع على فاتورة خارج الفترة — وده متوقع ومقبول.
-- ============================================================================
