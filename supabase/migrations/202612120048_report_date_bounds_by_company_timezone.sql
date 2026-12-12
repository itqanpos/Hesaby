-- ============================================================================
-- 202612120048_report_date_bounds_by_company_timezone.sql
--
-- إصلاح حدود التاريخ في تقريرين، بالاعتماد على توقيت الشركة (`companies.timezone`)
-- بدل توقيت الجلسة (UTC على Supabase).
--
-- 1) `sales.sale_date` نوعه timestamptz، والمقارنة القديمة كانت
--      and (v_to_date is null or x.sale_date <= v_to_date)
--    حيث `v_to_date` من نوع date. الـdate بيتحوّل لمنتصف ليل **توقيت الجلسة**
--    (UTC)، فاليوم الأخير كان بيتقطع عند 02:00 القاهرة بدل 24:00 — أي فاتورة
--    بعد 2 صباحًا من آخر يوم كانت بتتقص من غير أي رسالة خطأ.
--    القياس على الإنتاج: فترة «من 1 ديسمبر لحد النهاردة» كانت بترجع 770.00
--    بدل 940.00.
--
-- 2) حدود timestamptz محسوبة بتوقيت الشركة ومقارنة مباشرة مع العمود (sargable):
--      v_from_ts := (v_from_date::timestamp at time zone v_tz)
--      v_to_ts   := ((v_to_date + 1)::timestamp at time zone v_tz)
--      and x.sale_date >= v_from_ts
--      and x.sale_date <  v_to_ts
--
-- 3) الأعمدة اللي نوعها date (sale_returns.return_date, expenses.expense_date,
--    employee_salaries.salary_month) بتقارن بنفس حدود الشركة محوّلة لتاريخ،
--    **بدون `+ 1`** — لأن `v_to_ts` أصلًا بداية اليوم اللي بعد الفترة، فإضافة
--    يوم تاني كانت بتدخّل يوم زيادة (اتكشفت على الإنتاج: فترة 1–11 ديسمبر
--    كانت بترجع return_total = 135.00 بدل 105.00، والفرق مرتجعين يوم 12).
--      and (v_to_ts is null or x.return_date < ((v_to_ts at time zone v_tz)::date))
--
-- مفيش تغيير في الاسم ولا التوقيع ولا الصلاحيات ولا في تعريف الإيراد.
--
-- تحقق التنفيذ (كل رقم محسوب من الجداول بـSQL مستقل، مش بإعادة استخدام الدالة):
--   فترة 1–11 ديسمبر، شركة الاختبار:
--     gross_revenue      = 770.0000  = مجموع sales.total
--     return_total       = 105.0000  = مجموع sale_returns.total
--     operating_expenses = 0         = مجموع expenses.amount
--     salaries_expense   = 0         = مجموع employee_salaries
--   فترة 1–12 ديسمبر:
--     return_total       = 135.0000  = مجموع sale_returns.total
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
  v_from_ts   timestamptz;
  v_to_ts     timestamptz;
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

  -- حدود زمنية بتوقيت الشركة، مش مقارنة `date` بـ`date`.
  --
  -- `sale_date` نوعه timestamptz؛ لما نقارنه بـ`v_to_date` (date) بيتحوّل
  -- لمنتصف ليل **توقيت الجلسة** (UTC)، فيقطع اليوم الأخير عند 02:00 القاهرة:
  -- كل فاتورة بعد 2 صباحًا من آخر يوم في الفترة كانت بتتقص، والتقرير بيطلع
  -- ناقص من غير أي رسالة خطأ.
  v_from_ts := case when v_from_date is null then null
                    else (v_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when v_to_date is null then null
                    else ((v_to_date + 1)::timestamp at time zone v_tz) end;

  return query
  with s as (
    select coalesce(sum(x.total), 0) as v
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (v_from_ts is null or x.sale_date >= v_from_ts)
       and (v_to_ts   is null or x.sale_date <  v_to_ts)
  ),
  r as (
    select coalesce(sum(x.total), 0) as v
      from public.sale_returns x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (v_from_ts is null or x.return_date >= (v_from_ts at time zone v_tz)::date)
       and (v_to_ts   is null or x.return_date <  ((v_to_ts at time zone v_tz)::date))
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
           and (v_from_ts is null or sx.sale_date >= v_from_ts)
           and (v_to_ts   is null or sx.sale_date <  v_to_ts)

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
           and (v_from_ts is null or sr.return_date >= (v_from_ts at time zone v_tz)::date)
           and (v_to_ts   is null or sr.return_date <  ((v_to_ts at time zone v_tz)::date))
      ) t
  ),
  e as (
    select coalesce(sum(x.amount), 0) as v
      from public.expenses x
     where x.company_id = p_company_id
       and (v_from_ts is null or x.expense_date >= (v_from_ts at time zone v_tz)::date)
       and (v_to_ts   is null or x.expense_date <  ((v_to_ts at time zone v_tz)::date))
  ),
  sal as (
    select coalesce(sum(
             coalesce(x.base_amount, 0)
             + coalesce(x.bonuses, 0)
             - coalesce(x.deductions, 0)
           ), 0) as v
      from public.employee_salaries x
     where x.company_id = p_company_id
       and (v_from_ts is null or x.salary_month >= (v_from_ts at time zone v_tz)::date)
       and (v_to_ts   is null or x.salary_month <  ((v_to_ts at time zone v_tz)::date))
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
  v_from_ts   timestamptz;
  v_to_ts     timestamptz;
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

  -- حدود زمنية بتوقيت الشركة بدل مقارنة `date` بـ`date` (نفس إصلاح
  -- `report_profit_loss`): المقارنة القديمة كانت بتقص اليوم الأخير.
  v_from_ts := case when v_from_date is null then null
                    else (v_from_date::timestamp at time zone v_tz) end;
  v_to_ts   := case when v_to_date is null then null
                    else ((v_to_date + 1)::timestamp at time zone v_tz) end;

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
               (v_from_ts is null or s.sale_date >= v_from_ts)
               and (v_to_ts is null or s.sale_date <  v_to_ts)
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
                  and (v_from_ts is null
                       or sr2.return_date >= (v_from_ts at time zone v_tz)::date)
                  and (v_to_ts is null
                       or sr2.return_date <  ((v_to_ts at time zone v_tz)::date))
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
       and (v_from_ts is null or s.sale_date >= v_from_ts)
       and (v_to_ts   is null or s.sale_date <  v_to_ts)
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
           and (v_from_ts is null or sr.return_date >= (v_from_ts at time zone v_tz)::date)
           and (v_to_ts   is null or sr.return_date <  ((v_to_ts at time zone v_tz)::date))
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
           and (v_from_ts is null or sx.sale_date >= v_from_ts)
           and (v_to_ts   is null or sx.sale_date <  v_to_ts)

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
           and (v_from_ts is null or sr.return_date >= (v_from_ts at time zone v_tz)::date)
           and (v_to_ts   is null or sr.return_date <  ((v_to_ts at time zone v_tz)::date))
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
