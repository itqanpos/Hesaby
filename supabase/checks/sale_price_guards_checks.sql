-- فحص حراس سعر البيع — قراءة فقط، شغّله قبل وبعد أي تنفيذ.
-- ١) الدوال الأربعة موجودة وبتقرا sales_reps/sale_items صح؟
select p.proname,
       pg_get_function_identity_arguments(p.oid) as args,
       p.prosecdef as security_definer,
       p.proconfig::text as config
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('assert_sale_item_price_floor','assert_sale_pricing',
                     'enforce_sale_item_price_guard','enforce_sale_pricing_guard')
 order by 1;

-- ٢) التريجرز متصلة وعلى الجداول الصح؟
select c.relname as table_name, t.tgname, p.proname as function, t.tgenabled
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_proc p on p.oid = t.tgfoid
 where not t.tgisinternal
   and t.tgname in ('sale_items_price_guard','sales_price_guard')
 order by 1,2;

-- ٣) create_offline_sale بتنادي الأرضية؟
select (pg_get_functiondef(p.oid) like '%assert_sale_item_price_floor%') as offline_calls_floor,
       (pg_get_functiondef(p.oid) like '%assert_sale_item_price_floor%') as rep_calls_floor_via_offline
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.proname = 'create_offline_sale';

-- ٤) أي بيع مؤكد تحت الأرضية لسه موجود (تاريخيًا)؟ للعلم بس.
select count(*) as confirmed_below_floor_items
  from public.sale_items si
  join public.sales s on s.id = si.sale_id
  join public.products p on p.id = si.product_id
  left join public.product_units pu on pu.product_id = p.id and pu.unit_id = si.unit_id
  left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = s.branch_id
 where s.status = 'confirmed'
   and least(coalesce(p.selling_price,0)*coalesce(pu.conversion_factor,1),
             coalesce(nullif(ib.average_cost,0), p.cost_price, 0)*coalesce(pu.conversion_factor,1)) > 0
   and si.unit_price < least(coalesce(p.selling_price,0)*coalesce(pu.conversion_factor,1),
             coalesce(nullif(ib.average_cost,0), p.cost_price, 0)*coalesce(pu.conversion_factor,1)) - 0.005;
