-- 202612221700_get_rep_sales_total_required.sql
--
-- سجل الفواتير في تطبيق المندوب كان بيحسب «المتبقي» = total - paid_amount،
-- والفاتورة اللي اتغطت من رصيد سابق عندها paid_amount = 0، فالسجل يقول «آجلة
-- ومتبقي 32» بينما شاشة الفاتورة (sales.total_required) تقول المطلوب 0.
-- الحل: نفس العمود يوصل للسجل.
--
-- ⚠️ مهم: الدالة الحية ليها توقيع واحد بـ8 معاملات (فيه p_from_day/p_to_day
-- من 202612212200)، والتطبيق بينادي بـ6 معاملات بالاسم. إعادة تعريف التوقيع
-- القديم بـ6 معاملات بتخلق overload تاني وPostgREST بيرمي
-- «function is not unique». فالتعريف هنا هو التوقيع الـ8 الوحيد، والتوقيع
-- الـ6 اللي اتعمل بالغلط بيتشال.

begin;

-- التوقيع القديم بـ6 معاملات (اللي اتعمل بالغلط) والتوقيع الـ8 الحقيقي:
-- لازم الاتنين يتشالوا، لأن create or replace مش بتغيّر نوع الإرجاع.
drop function if exists public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer);
drop function if exists public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer, date, date);

CREATE OR REPLACE FUNCTION public.get_rep_sales(p_company_id uuid, p_sales_rep_id uuid, p_from_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_from_day date DEFAULT NULL::date, p_to_day date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, invoice_number text, customer_id uuid, customer_name text, sale_date timestamp with time zone, subtotal numeric, discount numeric, total numeric, total_required numeric, paid_amount numeric, payment_status text, status text, item_count integer, confirmed_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_from timestamptz := p_from_date;
  v_to   timestamptz := p_to_date;
begin
  if not (coalesce(public.current_sales_rep_id(p_company_id) = p_sales_rep_id, false)
          or public.has_company_role(p_company_id, array['owner','admin','manager'])) then
    raise exception 'الوصول لمبيعات المندوب ده مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

  -- تاريخ يومين (من التطبيق الجديد): النافذة بتتحسب بتوقيت الشركة هنا.
  if p_from_day is not null or p_to_day is not null then
    select w.from_ts, w.to_ts into v_from, v_to
      from public.company_day_window(p_company_id, p_from_day, p_to_day) w;
  end if;

  return query
    select
      s.id,
      s.invoice_number,
      s.customer_id,
      coalesce(c.name, 'عميل نقدي'),
      s.sale_date,
      coalesce(s.subtotal, 0),
      coalesce(s.discount, 0),
      coalesce(s.total, 0),
      -- المطلوب بعد تطبيق أي رصيد سابق؛ لو العمود فاضي نرجع للإجمالي.
      coalesce(s.total_required, s.total, 0),
      coalesce(s.paid_amount, 0),
      s.payment_status,
      s.status,
      coalesce((select count(*) from public.sale_items si where si.sale_id = s.id), 0)::integer,
      s.confirmed_at
    from public.sales s
    left join public.customers c on c.id = s.customer_id
    where s.company_id = p_company_id
      and s.sales_rep_id = p_sales_rep_id
      and s.status = 'confirmed'
      and (v_from is null or s.sale_date >= v_from)
      and (v_to   is null or s.sale_date <  v_to)
      and (
        p_search is null or p_search = ''
        or s.invoice_number ilike '%' || p_search || '%'
        or coalesce(c.name, '') ilike '%' || p_search || '%'
      )
    order by s.sale_date desc
    limit p_limit;
end;
$function$;

revoke all on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer, date, date) from public, anon;
grant execute on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer, date, date) to authenticated;

commit;
