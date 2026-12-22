-- فحص توجيه مخزن بيع المندوب — قراءة فقط، مفيش أي كتابة.
--
-- الاستعلام الأول: أي فاتورة مؤكدة لمندوب نوعه custody وحركاتها مش كلها على
-- مخزن عهدته = فاتورة اتخصمت من مخزن تاني (البلاغ الأصلي). المتوقع: صفر صفوف.
select c.name                      as company,
       s.invoice_number,
       s.created_at,
       s.total,
       sr.rep_type,
       rw.name                     as rep_custody_warehouse,
       string_agg(distinct mw.name || ' [' || mw.kind || ']', ', ') as movement_warehouses,
       count(*)                    as movement_rows,
       sum(sm.quantity)            as quantity
  from sales s
  join companies  c  on c.id  = s.company_id
  join sales_reps sr on sr.id = s.sales_rep_id
  left join warehouses rw on rw.id = sr.warehouse_id
  join stock_movements sm on sm.reference_type = 'sale' and sm.reference_id = s.id
  join warehouses mw on mw.id = sm.warehouse_id
 where s.status = 'confirmed'
   and sr.rep_type = 'custody'
 group by c.name, s.invoice_number, s.created_at, s.total, sr.rep_type, rw.name, s.id
having bool_or(mw.kind <> 'rep_custody' or mw.id is distinct from sr.warehouse_id)
 order by s.created_at desc;

-- الاستعلام الثاني: هل الدالتين على الحي هما النسخة الصح؟
select p.proname,
       (pg_get_functiondef(p.oid) like '%sales_reps sr%' and pg_get_functiondef(p.oid) like '%sr.warehouse_id%') as reads_sales_reps_warehouse,
       (pg_get_functiondef(p.oid) like '%مخزن العهدة للمندوب مش متظبط%')            as raises_on_missing_custody,
       (pg_get_functiondef(p.oid) like '%توجيه الحركة لمخزن العهدة%')               as has_dead_rep_routing_block
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('stock_movements_fill_warehouse', 'apply_stock_movement')
 order by p.proname;
