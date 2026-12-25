-- ============================================================================
-- 202612252300_custody_main_treasury_order.sql
--
-- ليه: `_custody_main_treasury` كانت `... and kind='main' limit 1` **من غير
-- `order by`**. لو شركة عندها أكتر من خزنة رئيسية، الصف اللي بيرجع مش محدد —
-- وتحويل العهدة (`custody_transfer_cash`) بيرفض أو بياخد من خزنة غير اللي
-- الفلوس فيها.
--
-- الوضع وقت الفحص (٢٥ ديسمبر ٢٠٢٦): صفر شركة عندها أكتر من خزنة رئيسية —
-- ٩ خزائن رئيسية في ٩ شركات. المخاطرة كامنة مش واقعة.
--
-- اللي بيعمله: `order by created_at, id` → الاختيار حتمي (نفس الصف كل مرة).
-- **مش** بيحل تعدّد الخزائن: الحل الصح لو الشركة بقت أكتر من واحدة إن الدوال
-- تاخد `treasury_id` صريح من المستدعي.
-- **مش** بيضيف فهرس فريد على `kind='main'`: ده قيد بيزنس (خزنة رئيسية لكل
-- فرع) وقرار منتج، مش إصلاح.
--
-- مفيش أي تغيير على صفوف أو صلاحيات: `CREATE OR REPLACE` بيحافظ على الـACL.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public._custody_main_treasury(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_id uuid;
begin
  select id into v_id
    from treasuries
   where company_id = p_company_id
     and kind = 'main'
   order by created_at, id
   limit 1;
  if v_id is null then raise exception 'No main treasury for company %', p_company_id; end if;
  return v_id;
end $function$;

-- تحقق: كل شركة عندها خزنة رئيسية واحدة بالظبط لازم ترجع نفس الخزنة.
do $$
declare r record; v_fn uuid;
begin
  for r in
    select company_id, min(id::text)::uuid as only_main
      from public.treasuries
     where kind = 'main'
     group by company_id
    having count(*) = 1
  loop
    v_fn := public._custody_main_treasury(r.company_id);
    if v_fn is distinct from r.only_main then
      raise exception 'CUSTODY_MAIN_CHECK_FAILED: company % expected % got %',
        r.company_id, r.only_main, v_fn;
    end if;
  end loop;
end $$;

commit;
