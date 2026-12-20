-- ============================================================================
-- 202612150060_next_invoice_number_definition.sql
--
-- مقترح — **مش منفذ**. بيسجّل في الريبو التعريف الحالي لـnext_invoice_number()
-- على الإنتاج (اتسحب من القاعدة 2026-12-14). 060 و061 اللي اتنفذوا على
-- الإنتاج مش موجودين في الريبو ولا في تاريخه، والتعريف ده هو اللي كان ناقص.
--
-- ملاحظات على التعريف نفسه (مسجّل زي ما هو، مش متعدّل):
--   * مش SECURITY DEFINER — بيشتغل بصلاحيات المُنادي.
--   * مفيهوش `SET search_path` — الدالة بتكتب في `sequences` بدون schema،
--     فلو حد غيّر search_path الجلسة، ممكن تتوجه لجدول تاني. مش خطر من
--     PostgREST (بيستخدم search_path ثابت)، بس يستاهل تصحيح لاحقًا.
--   * من غير أي فحص صلاحية: أي دور عنده EXECUTE بيقدر يناديها؛ اللي بيمنعه
--     فعليًا هو صلاحية INSERT على `sequences` للمُنادي.
--
-- اللي الملف بيعمله: يسجّل التعريف، وبعدين يقفل EXECUTE على public و anon،
-- ويثبّته لـauthenticated و service_role (التطبيق بيناديها كمستخدم معلّم
-- وقت إنشاء الفاتورة).
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.next_invoice_number()
 RETURNS text
 LANGUAGE plpgsql
AS $function$
DECLARE
    year_prefix TEXT;
    current_val INTEGER;
BEGIN
    year_prefix := to_char(CURRENT_DATE, 'YY');

    -- قفل الصف للعام الحالي لمنع التكرار
    INSERT INTO sequences (name, value)
    VALUES (year_prefix, 1)
    ON CONFLICT (name)
    DO UPDATE SET value = sequences.value + 1
    RETURNING value INTO current_val;

    RETURN year_prefix || '-' || LPAD(current_val::TEXT, 4, '0');
END;
$function$;

revoke all on function public.next_invoice_number() from public, anon;
grant execute on function public.next_invoice_number() to authenticated, service_role;

commit;

-- ---------------------------------------------------------------------------
-- تحقق (استعلام لوحده)
-- ---------------------------------------------------------------------------
-- المتوقع: has_function_privilege('anon', ...) = false،
--          has_function_privilege('authenticated', ...) = true
--
--   select has_function_privilege('anon', 'public.next_invoice_number()', 'EXECUTE') as anon_can,
--          has_function_privilege('authenticated', 'public.next_invoice_number()', 'EXECUTE') as authenticated_can;
