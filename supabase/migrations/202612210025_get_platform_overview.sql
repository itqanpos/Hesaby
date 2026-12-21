-- 202612210025_get_platform_overview.sql
-- ٣ منطقها مختلف — get_platform_overview()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.get_platform_overview()
 RETURNS TABLE(companies_total integer, companies_active integer, companies_trial integer, companies_suspended integer, companies_lifetime integer, companies_new_today integer, companies_new_this_month integer, companies_new_this_year integer, companies_active_last_7d integer, users_total integer, branches_total integer, sales_total bigint, sales_today bigint, sales_this_month bigint, products_total bigint, customers_total bigint, revenue_total numeric, revenue_this_month numeric, computed_at timestamp with time zone, recent_companies jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_now          timestamptz := now();
  v_today_start  timestamptz :=
    date_trunc('day',   v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_month_start  timestamptz :=
    date_trunc('month', v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_year_start   timestamptz :=
    date_trunc('year',  v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_7d_ago       timestamptz := v_now - interval '7 days';
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    (SELECT COUNT(*)::int FROM public.companies),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE subscription_status = 'active'
        AND NOT is_suspended AND NOT is_lifetime),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE subscription_status = 'trial' AND NOT is_suspended),
    (SELECT COUNT(*)::int FROM public.companies WHERE is_suspended = true),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE is_lifetime = true AND NOT is_suspended),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_today_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_month_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_year_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE updated_at >= v_7d_ago),
    (SELECT COUNT(*)::int FROM public.profiles),
    (SELECT COUNT(*)::int FROM public.branches),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided'),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided' AND sale_date >= v_today_start),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided' AND sale_date >= v_month_start),
    (SELECT COUNT(*)::bigint FROM public.products),
    (SELECT COUNT(*)::bigint FROM public.customers),
    (SELECT COALESCE(SUM(amount), 0)::numeric FROM public.subscription_payments),
    (SELECT COALESCE(SUM(amount), 0)::numeric FROM public.subscription_payments
      WHERE created_at >= v_month_start),
    v_now,
    (SELECT COALESCE(
              jsonb_agg(to_jsonb(t) ORDER BY t.created_at DESC),
              '[]'::jsonb)
       FROM (
         SELECT id, name, subscription_status, is_suspended, is_lifetime, created_at
           FROM public.companies
          ORDER BY created_at DESC
          LIMIT 5
       ) AS t
    );
END;
$function$;

-- md5(prosrc) على الحي: 1ef45b4877c8e008771eedf368a3c00f
