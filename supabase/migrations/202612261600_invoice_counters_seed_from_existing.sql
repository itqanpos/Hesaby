-- ============================================================================
-- 202612261600_invoice_counters_seed_from_existing.sql
--
-- **تبذير عدّاد الفواتير من أعلى رقم موجود فعلًا لكل شركة.**
--
-- المشكلة: `next_invoice_number(text)` (المسار اللي `create_invoice_atomic`
-- بينده) بيعتمد على `invoice_counters` بمفتاح (tenant_id, year, device_id).
-- أي مستأجر مالهوش صف في الجدول بياخد أول رقم `INV-<yy>-00001`، وده ممكن يكون
-- رقم مستخدم قبل كده. (مسار الفواتير المباشر في الكاشير — `sales` — عنده
-- عدّاده المستقل `company_invoice_counters` وده مش بيتأثر بالملف ده.)
--
-- الحل: لكل شركة عندها فواتير، بنحسب أعلى رقم تسلسلي في `invoices` و`sales`
-- (آخر مجموعة أرقام في رقم الفاتورة) وبنحط العدّاد عليه.
--
-- بنحسب أرقام الفواتير اللي بتبدأ بـ`INV-` بس. الأرقام القديمة اللي بشكل
-- تاني (`26-9F8E-9000` مثلًا) مش من نفس العائلة، وأخذ 9000 منها كان هيقفّز
-- عدّاد الشركة لرقم مالوش معنى.
--
-- دلالة `last_number`: هو **آخر رقم اتستخدم**، مش الرقم الجاي. الدالة بتزوّد
-- واحد عند الاستخدام، فالرقم الجاي بيبقى `max + 1` بالظبط.
--
-- idempotent: `on conflict … do update set last_number = greatest(...)` — تشغيله
-- تاني ماينزّلش عدّاد ولا يضرب خطأ.
--
-- `invoice_counters.tenant_id` عليه foreign key على `public.tenants`، فبنبذر
-- المستأجرين اللي ليهم صف هناك بس (فيه شركات في `companies` مش في `tenants`).
--
-- مفيش لمس لأي فاتورة موجودة، ومفيش DML على `invoices`/`sales`.
-- ============================================================================

with existing as (
    select tenant_id, (regexp_match(invoice_number, '([0-9]+)$'))[1]::bigint as no
      from public.invoices
     where invoice_number ~ '^INV-' and invoice_number ~ '[0-9]+$'
    union all
    select company_id as tenant_id, (regexp_match(invoice_number, '([0-9]+)$'))[1]::bigint as no
      from public.sales
     where invoice_number ~ '^INV-' and invoice_number ~ '[0-9]+$'
),
per_tenant as (
    select tenant_id, max(no) as max_no
      from existing
     where tenant_id is not null
     group by tenant_id
)
insert into public.invoice_counters (tenant_id, year, device_id, last_number, updated_at)
select tenant_id, to_char(now(), 'YY'), 'GLOBAL', max_no, now()
  from per_tenant
 where max_no is not null
   and tenant_id in (select id from public.tenants)
on conflict (tenant_id, year, device_id) do update
   set last_number = greatest(public.invoice_counters.last_number, excluded.last_number),
       updated_at  = now();
