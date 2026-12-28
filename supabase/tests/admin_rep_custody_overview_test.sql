-- ============================================================================
-- Test      : admin_rep_custody_overview_test.sql
-- Purpose   : يثبت إن دالة «نظرة العهد» بترجّع صف لكل مندوب نشط، وإن أرقامها
--             مطابقة للحساب المباشر من الجداول (قيمة العهدة، مبيعات النهارده
--             بتوقيت الشركة، التحصيل، حالة الوردية)، وإنها قراءة بس ومقفولة
--             عن anon.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f admin_rep_custody_overview_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * أي فحص بيفشل بيرمي exception (مش warning).
-- ============================================================================

\set ON_ERROR_STOP on

\if :{?test_company_id}
\else
  \set test_company_id ''
\endif

begin;

-- متغيّر psql مابيتقريش جوه $$...$$، فبنحطه في إعداد الجلسة (محلي للترانزاكشن).
select set_config('test.company_id', coalesce(:'test_company_id', ''), true);

do $$
declare
  v_company   uuid := nullif(current_setting('test.company_id', true), '')::uuid;
  v_rep       record;
  v_row       record;
  v_expected  numeric;
  v_tz        text;
  v_from      timestamptz;
  v_to        timestamptz;
  v_rows      int;
begin
  if v_company is null then
    -- اختر شركة فيها مندوب نشط عشان الفحص يبقى حقيقي.
    select sr.company_id into v_company
      from public.sales_reps sr
     where sr.is_active
     group by sr.company_id
     order by count(*) desc
     limit 1;
  end if;

  if v_company is null then
    raise notice 'مفيش شركة فيها مندوب نشط — الفحص محتاج بيانات. اتخطّى.';
    return;
  end if;

  -- ١) صف لكل مندوب نشط، ونفس عدد صفوف admin_list_rep_custody.
  select count(*) into v_rows
    from public.admin_rep_custody_overview(v_company);
  if v_rows <> (select count(*)
                  from public.sales_reps
                 where company_id = v_company and is_active) then
    raise exception 'عدد الصفوف مش مطابق لعدد المناديب النشطين (%).', v_rows;
  end if;

  -- ٢) الدالة قراءة بس: stable + security definer.
  if not exists (
    select 1 from pg_proc
     where proname = 'admin_rep_custody_overview'
       and pronamespace = 'public'::regnamespace
       and provolatile = 's'
       and prosecdef
  ) then
    raise exception 'الدالة لازم تكون stable security definer.';
  end if;

  -- ٣) anon مالوش حق التنفيذ.
  if has_function_privilege('anon',
       'public.admin_rep_custody_overview(uuid)', 'execute') then
    raise exception 'anon يقدر ينفّذ الدالة — لازم يكون مقفول.';
  end if;

  -- ٤) الأرقام مطابقة للحساب المباشر لكل مندوب عنده مخزن.
  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo') into v_tz
    from public.companies c where c.id = v_company;
  v_tz := coalesce(v_tz, 'Africa/Cairo');
  v_from := ((now() at time zone v_tz)::date)::timestamp at time zone v_tz;
  v_to   := v_from + interval '1 day';

  for v_rep in
    select sr.id, sr.warehouse_id, sr.user_id
      from public.sales_reps sr
     where sr.company_id = v_company and sr.is_active
  loop
    select * into v_row
      from public.admin_rep_custody_overview(v_company) o
     where o.sales_rep_id = v_rep.id;

    -- قيمة العهدة بسعر البيع = مجموع (الرصيد × سعر البيع).
    select coalesce(sum(wb.quantity_on_hand * coalesce(pr.selling_price, 0)), 0)
      into v_expected
      from public.warehouse_balances wb
      join public.products pr on pr.id = wb.product_id
     where wb.warehouse_id = v_rep.warehouse_id;
    if round(v_row.stock_value_sale, 2) <> round(v_expected, 2) then
      raise exception 'قيمة العهدة بسعر البيع مش مطابقة للمندوب % (%, %).',
        v_rep.id, v_row.stock_value_sale, v_expected;
    end if;

    -- قيمة العهدة بالتكلفة = الرصيد × متوسط تكلفة الفرع (أو cost_price).
    select coalesce(sum(wb.quantity_on_hand * coalesce(ac.unit_cost, pr.cost_price, 0)), 0)
      into v_expected
      from public.warehouse_balances wb
      join public.products pr on pr.id = wb.product_id
      left join (
        select x.product_id,
               case when sum(x.quantity_on_hand) > 0
                    then sum(x.quantity_on_hand * coalesce(x.average_cost, 0))
                         / sum(x.quantity_on_hand)
                    else coalesce(max(p2.cost_price), 0)
               end as unit_cost
          from public.inventory_balances x
          left join public.products p2 on p2.id = x.product_id
         where x.company_id = v_company
           and x.quantity_on_hand > 0
         group by x.product_id
      ) ac on ac.product_id = wb.product_id
     where wb.warehouse_id = v_rep.warehouse_id;
    if round(v_row.stock_value_cost, 2) <> round(v_expected, 2) then
      raise exception 'قيمة العهدة بالتكلفة مش مطابقة للمندوب % (%, %).',
        v_rep.id, v_row.stock_value_cost, v_expected;
    end if;

    -- مبيعات النهارده بتوقيت الشركة.
    select coalesce(sum(x.total), 0)
      into v_expected
      from public.sales x
     where x.company_id   = v_company
       and x.sales_rep_id = v_rep.id
       and x.status      <> 'cancelled'
       and x.sale_date   >= v_from
       and x.sale_date   <  v_to;
    if round(v_row.today_sales, 2) <> round(v_expected, 2) then
      raise exception 'مبيعات النهارده مش مطابقة للمندوب % (%, %).',
        v_rep.id, v_row.today_sales, v_expected;
    end if;

    -- التحصيل النهارده.
    select coalesce(sum(x.amount), 0)
      into v_expected
      from public.customer_payments x
     where x.company_id   = v_company
       and x.sales_rep_id = v_rep.id
       and x.created_at   >= v_from
       and x.created_at   <  v_to;
    if round(v_row.today_collections, 2) <> round(v_expected, 2) then
      raise exception 'تحصيل النهارده مش مطابق للمندوب % (%, %).',
        v_rep.id, v_row.today_collections, v_expected;
    end if;

    -- حالة الوردية.
    if v_row.shift_open <> exists (
      select 1 from public.shifts sh
       where sh.company_id = v_company
         and sh.status = 'open'
         and (sh.user_id = v_rep.user_id or sh.cashier_id = v_rep.user_id)
    ) then
      raise exception 'حالة الوردية مش مطابقة للمندوب %.', v_rep.id;
    end if;
  end loop;

  raise notice 'admin_rep_custody_overview: كل الفحوص عدّت (%).', v_company;
end $$;

rollback;
