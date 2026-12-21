-- 202612210032_report_receivables.sql
-- ٣ منطقها مختلف — report_receivables(p_company_id uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.report_receivables(p_company_id uuid)
 RETURNS TABLE(customer_id uuid, customer_name text, phone text, balance numeric)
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
  return query select * from public.report_receivables_core(p_company_id);
end;
$function$;

-- md5(prosrc) على الحي: cb03ce9fdaf727f6804a41f564e7a855
