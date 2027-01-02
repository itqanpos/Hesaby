-- ============================================================================
-- 202701010004_sales_client_uuid_indexes_registry.sql
--
-- تسجيل فهارس منع تكرار البيعة الأوفلاين اللي **موجودة على الحي** ومش موجودة
-- في الريبو.
--
-- الحقيقة اللي اتأكدت من الحي (٢ يناير): `public.sales` عليها ثلاث فهارس فريدة
-- متطابقة على `(company_id, client_uuid)`:
--
--   ux_sales_company_client_uuid
--   uniq_sales_company_client_uuid
--   sales_company_client_uuid_uk
--
-- منع التكرار شغال في الإنتاج بيهم. المشكلة إنهم مش جايين من أي ميجريشن في
-- الريبو، فأي بيئة تتبني من الريبو (staging جديد، أو استرجاع من باك أب) بتطلع
-- **من غير** الحماية دي، و`create_offline_sale` بتبقى محمية بقراءة قبل الإدخال
-- بس — والقراءة مش قيد.
--
-- الملف ده بيسجّلهم في الريبو عشان البيئات المبنية من الكود تطلع بنفس الحماية.
--
-- **مش مطلوب تنفيذه على الحي.** الأسماء هنا هي نفس أسماء الحي بالحرف، فلو
-- اتنفذ عليه `if not exists` بيطابقهم بالاسم ومش بيعمل حاجة. (لو اتسمّى أي
-- فهرس باسم رابع، كان هيتضاف فهرس مكرر — وده اللي اتشال قبل كده.)
--
-- إضافي بالكامل: فهارس بس. مفيش تعديل على دالة أو جدول أو صلاحية.
--
-- ----------------------------------------------------------------------------
-- فحص قبل التنفيذ في أي بيئة (اختياري، وبيوضّح إن القيد شغال):
--
--   select indexname from pg_indexes
--    where schemaname = 'public' and tablename = 'sales'
--      and indexdef ilike '%client_uuid%';
--
-- ----------------------------------------------------------------------------
-- مفيش ملف رول‌باك مقصود: `drop index` على الحي هينزع الحماية اللي شغالة
-- بقالها شهور. التراجع في بيئة مبنية من الريبو = إعادة بناء، مش حذف فهرس.
-- ============================================================================

begin;

create unique index if not exists ux_sales_company_client_uuid
  on public.sales using btree (company_id, client_uuid)
  where client_uuid is not null;

create unique index if not exists uniq_sales_company_client_uuid
  on public.sales using btree (company_id, client_uuid)
  where client_uuid is not null;

create unique index if not exists sales_company_client_uuid_uk
  on public.sales using btree (company_id, client_uuid)
  where client_uuid is not null;

comment on index public.ux_sales_company_client_uuid is
  'مفتاح تكرار البيعة الأوفلاين: نفس client_uuid ما يتكتبش مرتين في نفس الشركة. '
  'اتسجل في الريبو ٢ يناير لأنه كان على الحي بس.';

commit;
