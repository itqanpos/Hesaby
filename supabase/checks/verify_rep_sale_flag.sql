-- ============================================================================
-- Checks for 202612150131_rep_sale_flag_for_rep_attribution.sql — read-only.
-- ============================================================================

-- 1) التريجر بيقرا العلم، والدالة بتظبطه.
select
  position('hesaby.rep_sale' in pg_get_functiondef('public.sales_fill_rep_id()'::regprocedure)) > 0
    as trigger_checks_flag,
  position('set_config(''hesaby.rep_sale''' in pg_get_functiondef('public.create_rep_sale(uuid,uuid,jsonb)'::regprocedure)) > 0
    as rep_sale_sets_flag;

-- 2) كل بيعة من التطبيق الرئيسي (بدون مندوب في الطلب) لازم تبقى sales_rep_id = null
--    وحركتها على مخزن الفرع. بيوع تطبيق المندوب بس هي اللي عليها مندوب.
select s.created_at::date as day,
       (s.sales_rep_id is not null) as has_rep,
       count(*) as sales
  from public.sales s
 where s.company_id = '<company uuid>'
   and s.created_at > now() - interval '7 days'
 group by 1, 2
 order by 1 desc, 2;

-- 3) أي فاتورة عليها مندوب: حركة المخزون لازم تكون على مخزن عهدته.
select s.invoice_number, s.sales_rep_id, sr.warehouse_id as custody_wh,
       sm.warehouse_id as movement_wh, count(*) as movements
  from public.sales s
  join public.sales_reps sr on sr.id = s.sales_rep_id
  join public.stock_movements sm on sm.reference_type = 'sale' and sm.reference_id = s.id
 where s.company_id = '<company uuid>' and s.status = 'confirmed'
   and s.created_at > now() - interval '7 days'
 group by 1,2,3,4
 having sm.warehouse_id is distinct from sr.warehouse_id;
