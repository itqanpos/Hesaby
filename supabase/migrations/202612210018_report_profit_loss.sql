-- 202612210018_report_profit_loss.sql
-- ٣ منطقها مختلف — report_profit_loss(p_company_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.report_profit_loss(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(gross_revenue numeric, return_total numeric, net_revenue numeric, cost_of_goods_sold numeric, gross_profit numeric, operating_expenses numeric, salaries_expense numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'reports.financial')) then
    raise exception 'التقارير المالية مسحوبة من حسابك (reports.financial). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;
  return query select * from public.report_profit_loss_core(p_company_id, p_from, p_to);
end;
$function$;

-- md5(prosrc) على الحي: 12010d6e938936bc8acda6536f310d45
