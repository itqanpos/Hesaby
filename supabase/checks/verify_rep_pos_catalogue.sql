-- supabase/checks/verify_rep_pos_catalogue.sql
--
-- تحقق من get_rep_pos_catalogue بعد 062. قراءة فقط، مفيش أي كتابة.
-- شغّله كـpostgres (مالك الدوال) مش كـanon.

-- (أ) الدالة موجودة، بشكلها، وبصلاحياتها.
select p.oid::regprocedure::text as signature,
       p.prosecdef                as security_definer,
       p.provolatile              as volatility,     -- s = stable
       pg_get_userbyid(p.proowner) as owner,
       coalesce(
         array_agg(distinct case when a.grantee = 0 then 'PUBLIC'
                                 else pg_get_userbyid(a.grantee) end)
           filter (where a.privilege_type = 'EXECUTE'),
         '{}'
       ) as execute_grantees
  from pg_proc p
  left join aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
         on a.privilege_type = 'EXECUTE'
 where p.oid = to_regprocedure('public.get_rep_pos_catalogue(uuid,uuid)')
 group by p.oid;
-- المتوقع: صف واحد، security_definer = true، والمنح الصريح authenticated و
-- service_role بس (مفيش PUBLIC ولا anon).

-- (ب) تشغيل الدالة كمندوب بعينه من غير ما نغيّر أي حاجة:
--     1. حط معرّف مستخدم المندوب ومعرّف الشركة والفرع.
--     2. شغّل البلوك كله (BEGIN … ROLLBACK) — أي تغيير بيتلغي في الآخر.
begin;
select set_config(
  'request.jwt.claims',
  json_build_object('sub', '<REP_USER_ID>', 'role', 'authenticated')::text,
  true
);
-- أول صف: كام صنف شايفهم وكام إجمالي الكمية في عهدته
select count(*) as products, coalesce(sum(stock_qty), 0) as total_qty
  from public.get_rep_pos_catalogue('<COMPANY_ID>', '<BRANCH_ID>');
-- تاني صف: نفس الأصناف من رصيد مخزن العهدة مباشرة — لازم يطابق الأول
select count(*) as products, coalesce(sum(quantity_on_hand), 0) as total_qty
  from public.warehouse_balances wb
  join public.products p on p.id = wb.product_id and p.is_active = true
 where wb.warehouse_id = (
         select sr.warehouse_id from public.sales_reps sr
          where sr.id = public.current_sales_rep_id('<COMPANY_ID>')
       )
   and wb.company_id = '<COMPANY_ID>'
   and wb.quantity_on_hand > 0;
-- تالت صف: أصناف ليها رصيد في الفرع ومش في العهدة — لازم تكون بره الكتالوج
select count(*) as branch_only_products
  from public.inventory_balances ib
  join public.products p on p.id = ib.product_id and p.is_active = true
 where ib.branch_id = '<BRANCH_ID>'
   and ib.quantity_on_hand > 0
   and not exists (
     select 1 from public.warehouse_balances wb
      where wb.product_id = ib.product_id
        and wb.warehouse_id = (
              select sr.warehouse_id from public.sales_reps sr
               where sr.id = public.current_sales_rep_id('<COMPANY_ID>')
            )
        and wb.quantity_on_hand > 0
   );
rollback;

-- (ج) الحالة اللي محتاجة قرار: مندوب عنده مخزن عهدة مفيهوش أي رصيد.
--     1 = الكتالوج بيرجع فاضي (المندوب مش هيقدر يبيع حاجة).
select case
         when exists (
           select 1 from public.warehouse_balances wb
            where wb.warehouse_id = (
                    select sr.warehouse_id from public.sales_reps sr
                     where sr.id = public.current_sales_rep_id('<COMPANY_ID>')
                  )
              and wb.quantity_on_hand > 0
         ) then 0
         else 1
       end as custody_is_empty;
