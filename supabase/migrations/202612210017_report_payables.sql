-- 202612210017_report_payables.sql
-- ٣ منطقها مختلف — report_payables(p_company_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.report_payables(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(supplier_id uuid, invoice_count integer, total_purchases numeric, total_paid numeric, total_returned numeric, total_due numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_to timestamptz := coalesce(p_to, now());
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with linked as (            -- كل الدفعات المربوطة بفاتورة، مجمّعة على الفاتورة
    select sp.purchase_id, sum(sp.amount) as amount
      from public.supplier_payments sp
     where sp.company_id = p_company_id
       and sp.purchase_id is not null
     group by sp.purchase_id
  ),
  per_purchase as (           -- المدفوع على الفاتورة = الأعلى بين paid_amount والمربوط
    select p.supplier_id,
           p.purchase_date,
           p.total,
           greatest(coalesce(p.paid_amount, 0), coalesce(l.amount, 0)) as paid
      from public.purchases p
      left join linked l on l.purchase_id = p.id
     where p.company_id = p_company_id
       and p.status = 'confirmed'
       and p.supplier_id is not null
  ),
  pu as (                     -- للفترة المعروضة
    select pp.supplier_id, count(*) as cnt, sum(pp.total) as purchases
      from per_purchase pp
     where (p_from is null or pp.purchase_date >= p_from::date)
       and pp.purchase_date <= v_to::date
     group by pp.supplier_id
  ),
  paid_period as (
    select pp.supplier_id, sum(pp.paid) as paid
      from per_purchase pp
     where (p_from is null or pp.purchase_date >= p_from::date)
       and pp.purchase_date <= v_to::date
     group by pp.supplier_id
  ),
  standalone_period as (
    select sp.supplier_id, sum(sp.amount) as amount
      from public.supplier_payments sp
     where sp.company_id = p_company_id
       and sp.purchase_id is null
       and (p_from is null or sp.payment_date >= p_from::date)
       and sp.payment_date <= v_to::date
     group by sp.supplier_id
  ),
  ret_period as (
    select r.supplier_id, sum(r.total) as returns
      from public.purchase_returns r
     where r.company_id = p_company_id
       and r.status = 'confirmed'
       and r.supplier_id is not null
       and (p_from is null or r.return_date >= p_from::date)
       and r.return_date <= v_to::date
     group by r.supplier_id
  ),
  -- تراكمي من بداية الشركة: الرصيد مش بيتفلتر بالفترة.
  all_purchases as (
    select pp.supplier_id,
           sum(pp.total) as total,
           sum(pp.paid)  as paid
      from per_purchase pp
     group by pp.supplier_id
  ),
  all_standalone as (
    select sp.supplier_id, sum(sp.amount) as amount
      from public.supplier_payments sp
     where sp.company_id = p_company_id
       and sp.purchase_id is null
     group by sp.supplier_id
  ),
  all_returns as (
    select r.supplier_id, sum(r.total) as returns
      from public.purchase_returns r
     where r.company_id = p_company_id
       and r.status = 'confirmed'
       and r.supplier_id is not null
     group by r.supplier_id
  ),
  -- كل اسم مؤهَّل: أعمدة RETURNS TABLE بتبقى متغيرات OUT جوه الدالة، فأي
  -- `select supplier_id from pu` بيلبس بين العمود والمتغير ويفشل وقت النداء.
  keys as (
    select pu.supplier_id from pu
    union select pp.supplier_id from paid_period pp
    union select sp.supplier_id from standalone_period sp
    union select rp.supplier_id from ret_period rp
  ),
  balance as (
    select k.supplier_id,
           coalesce(ap.total, 0)
             - coalesce(ap.paid, 0)
             - coalesce(ast.amount, 0)
             - coalesce(ar.returns, 0) as due
      from keys k
      left join all_purchases  ap  on ap.supplier_id  = k.supplier_id
      left join all_standalone ast on ast.supplier_id = k.supplier_id
      left join all_returns    ar  on ar.supplier_id  = k.supplier_id
  )
  select k.supplier_id,
         coalesce(pu.cnt, 0)::integer,
         coalesce(pu.purchases, 0),
         coalesce(pp.paid, 0) + coalesce(sp2.amount, 0),
         coalesce(rp.returns, 0),
         coalesce(b.due, 0)
    from keys k
    left join pu               on pu.supplier_id  = k.supplier_id
    left join paid_period      pp on pp.supplier_id = k.supplier_id
    left join standalone_period sp2 on sp2.supplier_id = k.supplier_id
    left join ret_period       rp on rp.supplier_id = k.supplier_id
    left join balance          b  on b.supplier_id  = k.supplier_id
   where coalesce(pu.cnt, 0) > 0
      or coalesce(pp.paid, 0) + coalesce(sp2.amount, 0) <> 0
      or coalesce(b.due, 0) <> 0
   order by coalesce(b.due, 0) desc;
end;
$function$;

-- md5(prosrc) على الحي: af18e13832d9ca32457f54b94f9f70bb
