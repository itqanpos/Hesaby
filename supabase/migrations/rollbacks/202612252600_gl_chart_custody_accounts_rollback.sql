-- ============================================================================
-- rollback: 202612252600_gl_chart_custody_accounts.sql
--
-- بيرجّع `gl_seed_extra_accounts` لنسختها الحي (حسابين: 1401 و1302).
-- الحسابات اللي اتفتحت للشركات الجديدة بترجع زي ما هي (مفيش شركة اتعملت في
-- نفس اللحظة عمليًا)، ومفيش صفوف بتتمسح.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.gl_seed_extra_accounts(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inserted int := 0;
begin
  insert into public.gl_accounts (company_id, code, name, kind, normal_side)
  values
    (p_company_id, '1401', 'ضريبة القيمة المضافة (مدين)', 'asset',   'debit'),
    (p_company_id, '1302', 'فروق الجرد',                   'expense', 'debit')
  on conflict (company_id, code) do nothing;

  get diagnostics v_inserted = row_count;
  return v_inserted;
end;
$function$;

commit;
