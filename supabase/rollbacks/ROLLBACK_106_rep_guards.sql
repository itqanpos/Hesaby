-- ============================================================================
-- ROLLBACK — ترجيع get_rep_sales و get_rep_sale_detail للنسخة اللي قبل 106
-- (بدون حراس). التعريفات منقولة بالحرف من baseline الإنتاج، وهي نفس الأجسام
-- اللي 106 نفسها قالت إنها نقلتها.
--
-- ملاحظة: get_rep_sales بترجع LANGUAGE sql زي الأصل (106 حوّلتها plpgsql عشان
-- تقدر ترمي استثناء). الترجيع بيرجّعها sql — يعني الحارس بيتشال بالكامل.
--
-- الصلاحيات: بترجّع نفس منح ما قبل 106 (anon ❌ · authenticated ✅ · service_role
-- زي ما هو). الملف آمن يتكرر.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.get_rep_sale_detail(p_sale_id uuid, p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  select jsonb_build_object(
    'id', s.id,
    'invoice_number', s.invoice_number,
    'customer_id', s.customer_id,
    'customer_name', coalesce(c.name, 'عميل نقدي'),
    'customer_phone', c.phone,
    'sale_date', s.sale_date,
    'status', s.status,
    'payment_status', s.payment_status,
    'subtotal', s.subtotal,
    'discount', s.discount,
    'tax_amount', s.tax_amount,
    'total', s.total,
    'paid_amount', s.paid_amount,
    'notes', s.notes,
    'confirmed_at', s.confirmed_at,
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', si.id,
        'product_id', si.product_id,
        'product_name', coalesce(p.name, 'منتج محذوف'),
        'unit_id', si.unit_id,
        'unit_name', coalesce(u.name, 'قطعة'),
        'quantity', si.quantity,
        'unit_price', si.unit_price,
        'line_total', si.line_total
      ) order by si.id)
      from sale_items si
      left join products p on p.id = si.product_id
      left join units u on u.id = si.unit_id
      where si.sale_id = s.id
    ), '[]'::jsonb)
  ) into v_result
  from sales s
  left join customers c on c.id = s.customer_id
  where s.id = p_sale_id and s.company_id = p_company_id;

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_rep_sales(p_company_id uuid, p_sales_rep_id uuid, p_from_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100)
 RETURNS TABLE(id uuid, invoice_number text, customer_id uuid, customer_name text, sale_date timestamp with time zone, subtotal numeric, discount numeric, total numeric, paid_amount numeric, payment_status text, status text, item_count integer, confirmed_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select
    s.id,
    s.invoice_number,
    s.customer_id,
    coalesce(c.name, 'عميل نقدي'),
    s.sale_date,
    coalesce(s.subtotal, 0),
    coalesce(s.discount, 0),
    coalesce(s.total, 0),
    coalesce(s.paid_amount, 0),
    s.payment_status,
    s.status,
    coalesce((select count(*) from sale_items si where si.sale_id = s.id), 0)::integer,
    s.confirmed_at
  from sales s
  left join customers c on c.id = s.customer_id
  where s.company_id = p_company_id
    and s.sales_rep_id = p_sales_rep_id
    and s.status <> 'draft'
    and (p_from_date is null or s.sale_date >= p_from_date)
    and (p_to_date is null or s.sale_date <= p_to_date)
    and (
      p_search is null or p_search = ''
      or s.invoice_number ilike '%' || p_search || '%'
      or coalesce(c.name, '') ilike '%' || p_search || '%'
    )
  order by s.sale_date desc
  limit p_limit;
$function$;

revoke all on function public.get_rep_sale_detail(uuid, uuid) from public, anon;
grant execute on function public.get_rep_sale_detail(uuid, uuid) to authenticated;

revoke all on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer) from public, anon;
grant execute on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer) to authenticated;

notify pgrst, 'reload schema';

commit;
