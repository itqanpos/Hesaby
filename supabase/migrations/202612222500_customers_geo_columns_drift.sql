-- ============================================================================
-- 202612222500_customers_geo_columns_drift.sql
--
-- إصلاح drift: عمودين موجودين على الحي ومش موجودين في الريبو.
--
-- `get_rep_visit_plan` (وغيره) بيحسب مسافة الزيارة من
-- `customers.latitude` / `customers.longitude`:
--
--     case when ... and c.latitude is not null and c.longitude is not null
--          then round(6371 * acos(...))::numeric, 1) end as distance_km
--
-- العمودين موجودين على قاعدة الإنتاج، **ومفيش أي ميجريشن في الريبو بيضيفهم**
-- — الجدول الأصلي فيه `address` نصي بس. و PL/pgSQL مابيتحققش من الأعمدة وقت
-- إنشاء الدالة، فالميجريشن بيعدي بسلام. النتيجة: **أي rebuild من الميجريشنز
-- بيسيب الدالة بتفشل وقت التشغيل**، مش وقت البناء.
--
-- النوع والدقة منقولين من `sales_rep_visits.latitude/longitude`
-- (`numeric(10,7)`) عشان الاتنين يتكلموا بنفس الوحدة.
--
-- `if not exists` إلزامي: العمودين موجودين على الحي بالفعل، وبدونها
-- الميجريشن هيفشل هناك.
-- ============================================================================

begin;

alter table public.customers
  add column if not exists latitude  numeric(10,7),
  add column if not exists longitude numeric(10,7);

comment on column public.customers.latitude is
  'إحداثيات العميل — بتستخدم لحساب مسافة الزيارة في خطة المندوب. nullable: العميل ممكن يتسجل من غير موقع.';
comment on column public.customers.longitude is
  'إحداثيات العميل — بتستخدم لحساب مسافة الزيارة في خطة المندوب. nullable: العميل ممكن يتسجل من غير موقع.';

-- ---------------------------------------------------------------------------
-- التحقق: النوع لازم يطابق اللي على الحي، وإلا نوقف بدل ما نسيب عمود بنوع غلط.
-- ---------------------------------------------------------------------------
do $verify$
declare
  v_type     text;
  v_prec     integer;
  v_scale    integer;
  v_ref_type text;
  v_ref_prec integer;
  v_ref_scale integer;
begin
  select data_type, numeric_precision, numeric_scale
    into v_type, v_prec, v_scale
    from information_schema.columns
   where table_schema = 'public' and table_name = 'customers'
     and column_name = 'latitude';

  if v_type is null then
    raise exception 'customers.latitude لسه مش موجود بعد الميجريشن';
  end if;

  select data_type, numeric_precision, numeric_scale
    into v_ref_type, v_ref_prec, v_ref_scale
    from information_schema.columns
   where table_schema = 'public' and table_name = 'sales_rep_visits'
     and column_name = 'latitude';

  if v_ref_type is not null
     and (v_type, v_prec, v_scale) is distinct from (v_ref_type, v_ref_prec, v_ref_scale) then
    raise exception
      'نوع customers.latitude (%) مش مطابق لـsales_rep_visits.latitude (%) — وقف',
      format('%s(%s,%s)', v_type, v_prec, v_scale),
      format('%s(%s,%s)', v_ref_type, v_ref_prec, v_ref_scale);
  end if;

  -- الدالة اللي بتقرا الأعمدة موجودة وبتحسب المسافة فعلًا.
  if not exists (
    select 1
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname = 'get_rep_visit_plan'
       and position('c.latitude' in pg_get_functiondef(p.oid)) > 0
  ) then
    raise exception 'get_rep_visit_plan مش بتقرا c.latitude — راجع قبل ما تعتمد';
  end if;

  raise notice 'تم: customers.latitude/longitude موجودين بنفس نوع sales_rep_visits.';
end
$verify$;

commit;
