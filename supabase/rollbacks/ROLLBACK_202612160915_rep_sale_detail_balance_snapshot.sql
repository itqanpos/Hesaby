-- ============================================================================
-- ROLLBACK — ترجيع get_rep_sale_detail لنسخة 106 (من غير أرقام الرصيد).
-- التعريف منقول بالحرف من ميجريشن 106. آمن يتكرر.
-- ============================================================================

begin;

create or replace function public.get_rep_sale_detail(
  p_sale_id uuid,
  p_company_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_result jsonb;
  v_rep_id uuid;
begin
  -- الأول: الفاتورة دي في الشركة دي؟ لو لأ، بنرجّع null زي ما كانت بتعمل
  -- بالظبط (مفيش تسريب ومفيش تغيير في السلوك).
  select s.sales_rep_id
    into v_rep_id
    from public.sales s
   where s.id = p_sale_id
     and s.company_id = p_company_id;
  if not found then
    return null;
  end if;

  -- وبعدين: صاحب الفاتورة أو owner/admin/manager. فاتورة من غير مندوب
  -- (بيعة من الإدارة) مالهاش صاحب، فبتتقفل على الإدارة.
  if not (public.has_company_role(p_company_id,
                                  array['owner','admin','manager'])
          or coalesce(public.current_sales_rep_id(p_company_id) = v_rep_id,
                      false)) then
    raise exception 'الوصول لتفاصيل الفاتورة دي مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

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

revoke all on function public.get_rep_sale_detail(uuid, uuid) from public, anon;
grant execute on function public.get_rep_sale_detail(uuid, uuid) to authenticated;

notify pgrst, 'reload schema';

commit;
