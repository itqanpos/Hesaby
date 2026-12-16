-- ============================================================================
-- Migration : 202612160830_adopt_live_state_reports_core.sql
-- Purpose   : **adopt live state** — تسجيل دوال التقارير المالية الأربعة كما هي
--             على اللايف.
--
--             الأربعة دول مش موجودين في أي ميجريشن في الريبو، والريبو مش قادر
--             يبني التقارير المالية من غيره. الجسم تحت منقول من
--             `pg_get_functiondef` **حرفيًا**، بنفس المسافات والفواصل، عشان
--             المقارنة بعد التنفيذ تبقى بايت ببايت.
--
--             **نسخ أمين، مش تحسين.** أي تعديل على أي دالة هنا لازم يكون في
--             ميجريشن تانية منفصلة.
--
-- Source    : pg_get_functiondef من اللايف (Supabase project
--             emvqitmpdkkuyjzegyxf)، مسحوب 2026-12-16 08:22 القاهرة.
--             الملف الأصلي: report_core_functions_live_2026-12-16T0822.sql
--             (379 سطر، 16463 بايت).
--
-- التبعيات  : الأربعة بينادوا `public.is_company_member(uuid)` بس. الدالة دي
--             موجودة في الريبو (`202609300003_create_company_members.sql`)،
--             وفيها انحراف `search_path` مسجّل في ميجريشن منفصلة.
--
-- ملاحظة أمنية مهمة: الأربعة **SECURITY DEFINER** و`search_path = 'public'`
--             (زي اللايف بالحرف). يعني بيشتغلوا بصلاحيات مالك الدالة، والفحص
--             الوحيد اللي جوّهم هو العضوية (`is_company_member`).
--
--   ⚠ الأربعة SECURITY DEFINER وبيتخطوا RLS؛ accounting.view غير مفروضة.
--     تشديدها ميجريشن منفصلة تحتاج قرار مالك المنتج.
--
--             عمليًا: أي عضو في الشركة — حتى الكاشير — بيقدر ينادي
--             `report_profit_loss_core` مباشرة وياخد التقرير كامل. ده سلوك
--             اللايف الحالي، ومتغيّرش هنا — الميجريشن دي نسخ أمين.
-- ============================================================================

begin;

-- ===== report_payables_core =====
CREATE OR REPLACE FUNCTION public.report_payables_core(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(supplier_id uuid, invoice_count integer, total_purchases numeric, total_paid numeric, total_due numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with pu as (
    select x.supplier_id,
           count(*)     as cnt,
           sum(x.total) as purchases
      from public.purchases x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and x.supplier_id is not null
       and (p_from is null or x.purchase_date >= p_from::date)
       and (p_to   is null or x.purchase_date <= p_to::date)
     group by x.supplier_id
  ),
  pa as (
    select x.supplier_id, sum(x.amount) as paid
      from public.supplier_payments x
     where x.company_id = p_company_id
       and x.supplier_id is not null
       and (p_from is null or x.payment_date >= p_from::date)
       and (p_to   is null or x.payment_date <= p_to::date)
     group by x.supplier_id
  )
  select coalesce(pu.supplier_id, pa.supplier_id),
         coalesce(pu.cnt, 0)::integer,
         coalesce(pu.purchases, 0),
         coalesce(pa.paid, 0),
         coalesce(pu.purchases, 0) - coalesce(pa.paid, 0)
    from pu
    full join pa on pa.supplier_id = pu.supplier_id
   order by coalesce(pu.purchases, 0) - coalesce(pa.paid, 0) desc;
end;
$function$

;

-- ===== report_product_profit_core =====
CREATE OR REPLACE FUNCTION public.report_product_profit_core(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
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
$function$

;

-- ===== report_profit_loss_core =====
CREATE OR REPLACE FUNCTION public.report_profit_loss_core(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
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
$function$

;

-- ===== report_receivables_core =====
CREATE OR REPLACE FUNCTION public.report_receivables_core(p_company_id uuid)
 RETURNS TABLE(customer_id uuid, customer_name text, phone text, balance numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  select c.id,
         c.name,
         nullif(btrim(coalesce(c.phone, '')), ''),
         c.balance
    from public.customers c
   where c.company_id = p_company_id
     and c.balance > 0
   order by c.balance desc;
end;
$function$

;

-- ---------------------------------------------------------------------------
-- تحقّق: كل دالة موجودة، SECURITY DEFINER، و`search_path = 'public'`،
-- وجسمها فيه السطر المميز بتاعها. لو اللايف مختلف، الميجريشن تفشل كلها.
-- ---------------------------------------------------------------------------
do $guard$
declare
  r      record;
  v_bad  text[] := array[]::text[];
begin
  for r in
    select * from (values
      ('public.report_payables_core(uuid,timestamp with time zone,timestamp with time zone)',
       'full join pa on pa.supplier_id = pu.supplier_id'),
      ('public.report_product_profit_core(uuid,timestamp with time zone,timestamp with time zone)',
       'full join mv on mv.product_id = si.product_id'),
      ('public.report_profit_loss_core(uuid,timestamp with time zone,timestamp with time zone)',
       'from s, r, m, e, sal'),
      ('public.report_receivables_core(uuid)',
       'and c.balance > 0')
    ) as x(sig, token)
  loop
    if to_regprocedure(r.sig) is null then
      v_bad := v_bad || (r.sig || ': مش موجودة');
      continue;
    end if;

    if not (select p.prosecdef from pg_proc p
             where p.oid = to_regprocedure(r.sig)) then
      v_bad := v_bad || (r.sig || ': مش security definer');
    end if;

    if not (select coalesce('search_path=public' = any(p.proconfig), false)
              from pg_proc p where p.oid = to_regprocedure(r.sig)) then
      v_bad := v_bad || (r.sig || ': search_path مش public');
    end if;

    if position(r.token in (select p.prosrc from pg_proc p
                             where p.oid = to_regprocedure(r.sig))) = 0 then
      v_bad := v_bad || (r.sig || ': الجسم مش مطابق');
    end if;
  end loop;

  if cardinality(v_bad) > 0 then
    raise exception 'adopt_live_state reports_core: %', array_to_string(v_bad, ' | ');
  end if;
end
$guard$;

commit;
