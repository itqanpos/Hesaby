-- ============================================================================
-- Test      : create_offline_sale_components_guard_test.sql
-- Purpose   : يثبت إن `create_offline_sale` لسه بتحمي الوردية وقت القبض
--             (`shift_replay` + `shift_id` في sale_payments) بعد ما اتضاف
--             مسار مكوّنات الكرتونة — الغلطة دي حصلت مرة: نسخة من الدالة
--             مبنية على ميجريشن قديم مسحت البلوك والـCI عدّاها.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f create_offline_sale_components_guard_test.sql
--
-- القواعد: كله جوه transaction وبيترجع rollback، ومفيش أي كتابة.
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_def text;
begin
  select pg_get_functiondef(
           'public.create_offline_sale(uuid, uuid, jsonb)'::regprocedure)
    into v_def;

  if v_def is null then
    raise exception 'create_offline_sale مش موجودة';
  end if;

  -- 1) حارس تكرار الوردية لازم يفضل موجود.
  if position('shift_replay' in v_def) = 0 then
    raise exception
      'create_offline_sale مالهاش hesaby_guard_mark(''shift_replay'') — رجل الدفع الأوفلاين هتتختم بوردية وقت المزامنة';
  end if;

  -- 2) عمود shift_id لازم يفضل في كتابة sale_payments.
  if position('shift_id' in v_def) = 0 then
    raise exception
      'create_offline_sale مش بتكتب shift_id في sale_payments — الفلوس هتتحسب على درج غلط';
  end if;

  -- 3) مسار مكوّنات الكرتونة موجود.
  if position('sale_item_components' in v_def) = 0 then
    raise exception
      'create_offline_sale مش بتكتب sale_item_components — الكرتونة هتتحفظ من غير خصم مكوّنات';
  end if;

  raise notice 'create_offline_sale: shift guard + components path سليمين';
end $$;

rollback;
