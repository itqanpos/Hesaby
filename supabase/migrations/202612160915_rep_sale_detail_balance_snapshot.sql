-- ============================================================================
-- Migration : 202612160915_rep_sale_detail_balance_snapshot.sql
-- Purpose   : get_rep_sale_detail بترجّع الفاتورة بدون أرقام الرصيد
--             (previous_balance / total_required / paid_at_sale / new_balance /
--             balance_snapshot_at) رغم إن التريجر write_sale_balance_snapshot
--             بيجمّدها على صف الفاتورة وقت التأكيد.
--
--             النتيجة: شاشة معاينة الفاتورة في تطبيق المندوب بتقرا الحقول دي
--             من الـRPC، فبتلاقيها null، فبتطلع «أرقام الرصيد مش محفوظة للفاتورة
--             دي» وبتطبع الإيصال من غير «الرصيد السابق» ولا «الرصيد الجديد».
--
--             التغيير: الحقول الخمسة بتتضاف لمخرجات jsonb بس. مفيش تغيير في
--             الحراس، ولا في الصلاحيات، ولا في منطق الاستعلام، ولا في أي حقل
--             موجود (الترتيب والاسم زي ما هما).
--
-- آمنة تتكرر.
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
    'previous_balance', s.previous_balance,
    'total_required', s.total_required,
    'paid_at_sale', s.paid_at_sale,
    'new_balance', s.new_balance,
    'balance_snapshot_at', s.balance_snapshot_at,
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

-- تحقق مضاد: الحقول الجديدة موجودة، والحراس ما اتحلّوش، وanon لسه ممنوع.
do $$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.get_rep_sale_detail(uuid,uuid)'::regprocedure);

  if position('previous_balance' in v_def) = 0
     or position('total_required' in v_def) = 0
     or position('paid_at_sale' in v_def) = 0
     or position('new_balance' in v_def) = 0
     or position('balance_snapshot_at' in v_def) = 0 then
    raise exception 'get_rep_sale_detail is missing the balance snapshot fields';
  end if;

  if position('has_company_role' in v_def) = 0 then
    raise exception 'get_rep_sale_detail lost its role guard';
  end if;
  if position('current_sales_rep_id' in v_def) = 0 then
    raise exception 'get_rep_sale_detail lost its rep-isolation guard';
  end if;
  if has_function_privilege('anon',
       'public.get_rep_sale_detail(uuid,uuid)'::regprocedure, 'EXECUTE') then
    raise exception 'anon must not execute get_rep_sale_detail';
  end if;

  raise notice 'rep sale detail returns the balance snapshot now';
end $$;

notify pgrst, 'reload schema';

commit;
