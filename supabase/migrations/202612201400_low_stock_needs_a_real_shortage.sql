-- ============================================================================
-- 202612201400_low_stock_needs_a_real_shortage.sql
--
-- الأساس: نسخة `report_low_stock` من 202612191000_warehouse_scoped_stock.sql
-- (التوقيع ثلاثي: الشركة + الفرع + المخزن).
--
-- المشكلة: التقرير كان بيرجّع أي صنف `min_stock > 0` ورصيده ≤ الحد. لو الشركة
-- مسجّلة `min_stock = 0` لكل الأصناف، التقرير بيرجّع صفر. ولو رجّعنا «كل صنف
-- رصيده صفر» (زي نسخة 202612120030) بيرجّع كل أصناف الشركة — 1114 صف معظمها
-- أصناف عمرها ما اتخزنت أصلًا ولا ليها أي حركة مخزون.
--
-- التعريف الجديد — الصنف يظهر لو:
--   (أ) عنده حد أدنى مسجّل (`min_stock > 0`) ورصيده أقل من أو يساوي الحد، أو
--   (ب) رصيده صفر **وعنده حركة مخزون سابقة** — يعني كان متخزن ونفد.
-- الأصناف اللي عمرها ما اتحركت متظهرش: مفيش نقص حقيقي، ده صنف ما دخلش المخزن.
--
-- مفيش تغيير في أي جدول أو داتا. create or replace فقط (الصلاحيات بتفضل زي
-- ما هي)، وفيه حارس بيتأكد إن النسخة الحية هي نسخة 19/12 قبل الاستبدال.
-- ============================================================================

do $guard$
declare
  v_def text;
begin
  select pg_get_functiondef(p.oid)
    into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'report_low_stock'
   limit 1;

  if v_def is null then
    raise exception 'report_low_stock مش موجودة على القاعدة — وقف';
  end if;

  -- نسخة 19/12 (المخزن) فيها الشرايط دي. أي نسخة تانية = وقف.
  if v_def not like '%p.min_stock - coalesce(b.qty, 0)%'
     or v_def not like '%warehouse_balances%' then
    raise exception 'نسخة report_low_stock على القاعدة مختلفة — وقف ومتكمّلش';
  end if;
end $guard$;

create or replace function public.report_low_stock(
  p_company_id uuid,
  p_branch_id uuid default null,
  p_warehouse_id uuid default null
)
 returns table(product_id uuid, product_name text, quantity_on_hand numeric, min_stock numeric, deficit numeric)
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id, sum(x.quantity_on_hand) as qty
      from (
        select ws.product_id, ws.quantity_on_hand
          from public.warehouse_balances ws
         where p_warehouse_id is not null
           and ws.company_id = p_company_id
           and ws.warehouse_id = p_warehouse_id
        union all
        select ib.product_id, ib.quantity_on_hand
          from public.inventory_balances ib
         where p_warehouse_id is null
           and ib.company_id = p_company_id
           and ib.quantity_on_hand > 0
           and (p_branch_id is null or ib.branch_id = p_branch_id)
      ) x
     group by x.product_id
  ),
  moved as (
    -- الأصناف اللي دخلت المخزن فعلًا يوم من الأيام.
    select distinct m.product_id
      from public.stock_movements m
     where m.company_id = p_company_id
       and (p_branch_id is null or m.branch_id = p_branch_id)
  )
  select p.id,
         p.name,
         coalesce(b.qty, 0),
         coalesce(p.min_stock, 0),
         coalesce(p.min_stock, 0) - coalesce(b.qty, 0)
    from public.products p
    left join b on b.product_id = p.id
   where p.company_id = p_company_id
     and coalesce(p.is_active, true)
     and (
       -- (أ) تحت الحد الأدنى المسجّل
       (p.min_stock is not null
        and p.min_stock > 0
        and coalesce(b.qty, 0) <= p.min_stock)
       -- (ب) نفد بعد ما كان متخزن
       or (coalesce(b.qty, 0) <= 0
           and exists (select 1 from moved mv where mv.product_id = p.id))
     )
   order by coalesce(p.min_stock, 0) - coalesce(b.qty, 0) desc;
end;
$function$;
