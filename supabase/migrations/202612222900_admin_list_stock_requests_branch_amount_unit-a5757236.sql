-- ============================================================================
-- Migration : 202612222900_admin_list_stock_requests_branch_amount_unit.sql
-- Purpose   : شاشة «طلبات التوريد» الجديدة على الموبايل محتاجة تلات حقول
--             مش موجودة في الرد الحالي: اسم الفرع، اسم الوحدة، والمبلغ.
--
-- اللي بيضاف (كلهم قراءة، مفيش أي تغيير على الجداول):
--   * branch_name  — فرع المندوب صاحب الطلب.
--   * unit_name    — وحدة الصنف الافتراضية، جوه كل بند في items.
--   * amount       — **سعر البيع الحالي × الكمية**، مجموع على البنود.
--
-- قاعدة المبلغ (قرار محمد، 22 ديسمبر):
--   * الرقم ده **سعر البيع الحالي** وقت القراءة — **مش** قيمة الطلب وقت
--     إرساله. لو السعر اتغير بعد الطلب، الرقم ده مش اللي المندوب شافه.
--     (قيمة وقت الطلب = عمود جديد على الجدول، وقرار تاني — مش هنا.)
--   * لو أي بند منتجه اتشال أو ملوش سعر بيع → **amount = null**، مش صفر.
--     صفر معناه «قيمته صفر»، وده كذب. بند واحد مجهول يخلّي الإجمالي مجهول.
--
-- joins: كلهم **left** — طلب من فرع اتشال أو مندوب اتمسح لازم يفضل ظاهر
--        في القايمة، مش يختفي.
--
-- التوقيع: نفس اسم الدالة بنفس المعامل (uuid) — الرد بقى فيه أعمدة زيادة،
-- فالعميل القديم اللي بيقرا بالاسم مش بيتأثر، والجديد بيقرا الحقول الزيادة.
-- ============================================================================

begin;

drop function if exists public.admin_list_stock_requests(uuid);

CREATE OR REPLACE FUNCTION public.admin_list_stock_requests(p_company_id uuid)
 RETURNS TABLE(
   id uuid,
   sales_rep_id uuid,
   rep_name text,
   branch_name text,
   items jsonb,
   amount numeric,
   status text,
   admin_notes text,
   created_at timestamp with time zone
 )
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not public.has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  return query
  with base as (
    select r.id,
           r.sales_rep_id,
           r.items            as raw_items,
           r.status,
           r.admin_notes,
           r.created_at,
           coalesce(pr.full_name, 'Rep') as rep_full_name,
           b.name             as branch_name
      from public.custody_stock_requests r
      left join public.sales_reps sr on sr.id = r.sales_rep_id
      left join public.profiles   pr on pr.user_id = sr.user_id
      left join public.branches   b  on b.id = sr.branch_id
     where r.company_id = p_company_id
  ),
  lines as (
    select base.id,
           jsonb_agg(
             jsonb_build_object(
               'product_id',   prod.id,
               'product_name', prod.name,
               'quantity',     (i->>'quantity')::numeric,
               'unit_name',    u.name,
               -- سعر الوحدة الحالي، وnull لو المنتج اتشال أو ملوش سعر
               'line_amount',  case
                                 when prod.id is null or prod.selling_price is null
                                   then null
                                 else (i->>'quantity')::numeric * prod.selling_price
                               end
             )
             order by prod.name
           ) as items,
           -- الإجمالي مجهول لو أي بند مجهول — مش مجموع جزئي
           case
             when bool_and(prod.id is not null and prod.selling_price is not null)
               then sum((i->>'quantity')::numeric * prod.selling_price)
             else null
           end as amount
      from base
      cross join lateral jsonb_array_elements(base.raw_items) as i
      left join public.products prod on prod.id = (i->>'product_id')::uuid
      left join public.units    u    on u.id = prod.default_unit_id
     group by base.id
  )
  select base.id,
         base.sales_rep_id,
         base.rep_full_name,
         base.branch_name,
         coalesce(lines.items, '[]'::jsonb),
         lines.amount,
         base.status,
         base.admin_notes,
         base.created_at
    from base
    left join lines on lines.id = base.id
   order by base.created_at desc;
end $function$;

revoke all on function public.admin_list_stock_requests(uuid) from public, anon;
grant execute on function public.admin_list_stock_requests(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- التحقق: التوقيع واحد، والأعمدة الزيادة موجودة، والدالة بتشتغل
-- ---------------------------------------------------------------------------
do $$
declare
  v_cols int;
begin
  -- فحص التوقيع بس. مفيش نداء للدالة هنا: على قاعدة نضيفة (CI / Rebuild DB)
  -- مفيش claims، والدالة بترمي «Permission denied» والميجريشن كان هيفشل.
  -- النداء الحقيقي مكانه على الحي بعد التطبيق.
  select count(*) into v_cols
    from information_schema.parameters
   where specific_schema = 'public'
     and specific_name like 'admin_list_stock_requests%'
     and parameter_mode = 'OUT';

  if v_cols <> 9 then
    raise exception 'الرد لازم 9 أعمدة، لقيت %', v_cols;
  end if;
  raise notice 'تم. admin_list_stock_requests بترجّع % أعمدة.', v_cols;
end $$;

commit;
