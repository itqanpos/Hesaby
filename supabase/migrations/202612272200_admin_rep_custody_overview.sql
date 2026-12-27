-- نظرة واحدة على عهد المناديب: كل أرقام القايمة في نداء واحد.
--
-- admin_list_rep_custody بترجّع الرصيد النقدي والكمية، لكن شاشة «العهدة
-- والمندوبين» محتاجة كمان قيمة العهدة بالجنيه، ومبيعات النهارده، والتحصيل،
-- وحالة الوردية. عملها نداء لكل مندوب معناه 2×N رحلة شبكة على الموبايل.
--
-- قراءة بس: مفيش أي كتابة، ولا تعديل على أي دالة أو جدول موجود.

create or replace function public.admin_rep_custody_overview(p_company_id uuid)
returns table (
  sales_rep_id       uuid,
  user_id            uuid,
  full_name          text,
  rep_type           text,
  treasury_id        uuid,
  warehouse_id       uuid,
  is_provisioned     boolean,
  cash_balance       numeric,
  total_stock_qty    numeric,
  distinct_products  integer,
  cash_last_movement timestamptz,
  stock_value_cost   numeric,
  stock_value_sale   numeric,
  today_sales        numeric,
  today_invoices     integer,
  today_collections  numeric,
  shift_open         boolean,
  shift_opened_at    timestamptz
)
language plpgsql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_tz   text;
  v_from timestamptz;
  v_to   timestamptz;
begin
  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  -- «النهارده» بتوقيت الشركة مش UTC: فاتورة الساعة ١١ بالليل لازم تتحسب
  -- على اليوم اللي المستخدم شايفه.
  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = p_company_id;
  v_tz := coalesce(v_tz, 'Africa/Cairo');
  v_from := ((now() at time zone v_tz)::date)::timestamp at time zone v_tz;
  v_to   := v_from + interval '1 day';

  return query
    with avg_cost as (
      -- نفس أساس التكلفة اللي `stock_valuation_detail` بتستخدمه: متوسط
      -- تكلفة الفرع لو فيه رصيد، وإلا `products.cost_price`. الرقم هنا لازم
      -- يطابق شاشة «تقييم المخزون»، وإلا صاحب المحل بيسأل ليه رقمين لنفس البضاعة.
      select x.product_id,
             case when sum(x.quantity_on_hand) > 0
                  then sum(x.quantity_on_hand * coalesce(x.average_cost, 0))
                       / sum(x.quantity_on_hand)
                  else coalesce(max(p.cost_price), 0)
             end as unit_cost
        from public.inventory_balances x
        left join public.products p on p.id = x.product_id
       where x.company_id = p_company_id
         and x.quantity_on_hand > 0
       group by x.product_id
    )
    select sr.id,
           sr.user_id,
           coalesce(p.full_name, 'بدون اسم'),
           sr.rep_type,
           sr.treasury_id,
           sr.warehouse_id,
           (sr.treasury_id is not null and sr.warehouse_id is not null),
           coalesce(s.cash_balance, 0)::numeric(14,2),
           coalesce(s.total_stock_qty, 0)::numeric(14,3),
           coalesce(s.distinct_products, 0)::int,
           s.cash_last_movement,
           coalesce(v.value_cost, 0)::numeric(14,2),
           coalesce(v.value_sale, 0)::numeric(14,2),
           coalesce(sl.total, 0)::numeric(14,2),
           coalesce(sl.invoices, 0)::int,
           coalesce(cp.total, 0)::numeric(14,2),
           (sh.opened_at is not null),
           sh.opened_at
      from public.sales_reps sr
      left join public.profiles p on p.user_id = sr.user_id
      left join public.rep_custody_summary s on s.sales_rep_id = sr.id
      -- قيمة العهدة بالتكلفة (نفس أساس تقييم المخزون) وبسعر البيع كمان،
      -- والواجهة بتعرض التكلفة — رقم واحد لنفس البضاعة في كل الشاشات.
      left join lateral (
        select sum(wb.quantity_on_hand
                   * coalesce(ac.unit_cost, pr.cost_price, 0))    as value_cost,
               sum(wb.quantity_on_hand
                   * coalesce(pr.selling_price, 0))               as value_sale
          from public.warehouse_balances wb
          join public.products pr on pr.id = wb.product_id
          left join avg_cost ac on ac.product_id = wb.product_id
         where wb.warehouse_id = sr.warehouse_id
      ) v on true
      left join lateral (
        select sum(x.total) as total, count(*) as invoices
          from public.sales x
         where x.company_id   = p_company_id
           and x.sales_rep_id = sr.id
           and x.status      <> 'cancelled'
           and x.sale_date   >= v_from
           and x.sale_date   <  v_to
      ) sl on true
      left join lateral (
        select sum(x.amount) as total
          from public.customer_payments x
         where x.company_id   = p_company_id
           and x.sales_rep_id = sr.id
           and x.created_at   >= v_from
           and x.created_at   <  v_to
      ) cp on true
      left join lateral (
        select min(sh2.opened_at) as opened_at
          from public.shifts sh2
         where sh2.company_id = p_company_id
           and sh2.status     = 'open'
           and (sh2.user_id = sr.user_id or sh2.cashier_id = sr.user_id)
      ) sh on true
     where sr.company_id = p_company_id
       and sr.is_active  = true
     order by p.full_name nulls last, sr.id;
end $function$;

revoke all on function public.admin_rep_custody_overview(uuid) from public, anon;
grant execute on function public.admin_rep_custody_overview(uuid)
  to authenticated, service_role;
