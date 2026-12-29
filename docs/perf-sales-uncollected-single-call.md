# تقليل نداءات «غير المحصل» في شاشة فواتير البيع

## الحالة

فرع تحضيري — **متطبّقش على قاعدة الإنتاج**. الميجريشن إضافي وآمن (`create or replace` لدالة جديدة)، لكن القرار للمستخدم.

## المشكلة المقاسة

شاشة «فواتير البيع» بتفتح بـ8 طلبات مستقلة:

| الطلب | المصدر |
|---|---|
| قايمة الفواتير | `salesProvider` → `listSalesPage` |
| كل العملاء | `customersProvider` (لأسماء العملاء في القايمة والبحث) |
| أسماء البائعين | `saleSellerNamesProvider` |
| مدفوعات كل الفواتير | `salesMoneyMapsProvider` (1) |
| مرتجعات كل الفواتير | `salesMoneyMapsProvider` (2) |
| كارت «اليوم/الشهر» | `salesDayMonthTotalsProvider` (RPC) |
| «غير المحصل» للشهر | `salesUncollectedTotalsProvider` (RPC) |
| «غير المحصل» لكل الفترات | `salesUncollectedTotalsProvider` (RPC) |

من `perf_samples` (قياس التطبيق نفسه):

- أندرويد: `query_sales_list_page` متوسط 760ms (p95 1330ms)، `rpc_sales_uncollected_total` متوسط 648ms.
- ويب: قايمة الفواتير متوسط 763ms (p95 2017ms)، الـRPC متوسط 946ms (أقصى 3576ms).
- الشاشة كاملة (ويب): متوسط 653ms، أقصى 3576ms.

الخادم مش هو المشكلة: نفس الاستعلامات على قاعدة الإنتاج بتتنفّذ في 140–144ms، والفهارس موجودة، وحجم الردود 7–18KB. التكلفة الحقيقية هي **عدد رحلات الشبكة** على موبايل.

## التغيير المقترح

ميجريشن `202612300900_sales_uncollected_summary.sql`:

```sql
sales_uncollected_summary(p_company_id, p_branch_id, p_month_from, p_month_to)
  -> { "month": <sales_uncollected_total للشهر>, "all_time": <sales_uncollected_total لكل الفترات> }
```

بنتنادي نفس الدالة الموجودة مرتين **جوه القاعدة**، فالأرقام هي هي بالحرف — مفيش أي منطق جديد.

بعد كده التطبيق يستخدم نداء واحد بدل اتنين (`salesUncollectedTotalsProvider` يقرا من الدالة الجديدة)، وعدد طلبات الشاشة يبقى 7.

## القياس المتوقع

- رحلة شبكة واحدة أقل على شاشة الفواتير.
- الطلبات الثمانية بتتبعت مع بعض، فاللي بيحدد زمن الشاشة هو أبطأها؛ المكسب المباشر في زمن الانتظار محدود، لكنه بيقلل الازدحام على نفس الاتصال (عدد الطلبات المتوازية محدود، فالفائض بيصطف ويستنى RTT كامل).
- المتوقع على موبايل: **150–400ms أقل** في أسوأ حالة (الطلب اللي كان مصطّف)، وقياسها مش مضمون قبل التطبيق — لازم نقيس بعد النشر بنفس مقاييس `perf_samples` (`screen_open` لمسار `/sales` و`rpc_sales_uncollected_total`).

## طريقة التحقق بعد التطبيق

```sql
select screen, metric, count(*) n,
       round(avg(value_ms)::numeric,1) avg_ms,
       round(percentile_cont(0.95) within group (order by value_ms)::numeric,1) p95
  from perf_samples
 where occurred_at > now() - interval '3 days'
   and (metric = 'screen_open' or metric like '%uncollected%')
 group by 1,2 order by 1,2;
```

## الخطوة اللي بعدها لو اتوافق عليه

1. طبّق الميجريشن على قاعدة الإنتاج (آمن، وقابل للتراجع بـ`ROLLBACK_...`).
2. غيّر `salesUncollectedTotalsProvider` يقرا من `sales_uncollected_summary` مرة واحدة.
3. قِس وقارن.
