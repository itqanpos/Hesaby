-- ============================================================================
-- 202612252600_gl_chart_custody_accounts.sql
--
-- **ملاحظة المحاسب (2026-12-25):** الشركة الجديدة بتطلع بـ**١٨** حساب:
-- ١٦ في `_gl_seed_chart_core` (1101 · 1102 · 1201 · 1301 · 2101 · 2201 · 2301 ·
-- 3101 · 3201 · 4101 · 4102 · 4201 · 5101 · 5201 · 5301 · 5401) + ٢ في
-- `gl_seed_extra_accounts` (1401 · 1302). وفيهم ناقص اتنين:
--   * **1203 «عهد وأمانات الموظفين»** — حساب العهدة النقدية للمندوب. من غيره
--     `gl_post_cash_transfer` بيحل حساب الخزنة والعهدة لنفس الكود (1101)
--     وبيرجع بدون قيد، فتحويل العهدة بيضيع من الدفاتر بصمت.
--   * **1299 «حركات خزنة غير مصنفة»** — الطرف المقابل لحركة نقدية من غير
--     مستند واضح.
--
-- المرجع: **١٦ → ١٨** في `_gl_seed_chart_core`، يعني **١٨ → ٢٠** لإجمالي حساب
-- الشركة الجديدة (الاتنين متسقين — الفرق في نطاق العدّ بس). **الشركات الموجودة ما بتتغيّرش** — الزرع
-- بيحصل وقت إنشاء الشركة، فالحسابين بيدخلوا للشركات الجديدة بس (قرار محمد).
--
-- الدالة من التعريف الحي (202612201200).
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
    (p_company_id, '1302', 'فروق الجرد',                   'expense', 'debit'),
    -- عهد وأمانات الموظفين: حساب العهدة النقدية للمندوب. من غيره
    -- `gl_post_cash_transfer` بيلاقي نفس كود الخزنة للرجلين وبيرجع بدون قيد.
    (p_company_id, '1203', 'عهد وأمانات الموظفين',          'asset',   'debit'),
    -- حركات خزنة مش مصنفة: الطرف المقابل لأي حركة نقدية من غير مستند واضح.
    (p_company_id, '1299', 'حركات خزنة غير مصنفة',          'asset',   'debit')
  on conflict (company_id, code) do nothing;

  get diagnostics v_inserted = row_count;
  return v_inserted;
end;
$function$;

commit;
