# دين تقني: `sale_date` نوعه timestamptz وباقي أعمدة التاريخ `date`

## المشكلة

| الجدول | العمود | النوع |
|---|---|---|
| `sales` | `sale_date` | **timestamptz** |
| `sale_returns` | `return_date` | date |
| `expenses` | `expense_date` | date |
| `employee_salaries` | `salary_month` | date |
| `purchases` | `purchase_date` | date |

أي دالة تقارير بتقارن مدى زمني لازم تتعامل مع النوعين. المقارنة الساذجة
`sale_date <= v_to_date` (timestamptz مع date) بتحوّل الـdate لمنتصف ليل
**توقيت الجلسة** (UTC على Supabase)، فاليوم الأخير بيتقطع عند 02:00 القاهرة:
كل فاتورة بعد الساعة 2 صباحًا من آخر يوم في الفترة كانت بتتقص، والتقرير
بيطلع ناقص من غير أي رسالة خطأ.

ده مش تفصيل أكاديمي: تقرير «لحد النهاردة» كان بيقص مبيعات اليوم كله تقريبًا
(770 بدل 830 في شركة الاختبار، ديسمبر 2026).

## القاعدة اللي لازم تتبعها أي دالة تقارير جديدة

استخدم حدود زمنية بتوقيت الشركة، وقارن العمود بيها مباشرة (sargable):

```sql
v_tz      := coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo');
v_from_ts := (v_from_date::timestamp at time zone v_tz);
v_to_ts   := ((v_to_date + 1)::timestamp at time zone v_tz);

-- للعمود timestamptz
and (v_to_ts is null or x.sale_date < v_to_ts)

-- للعمود date
and (v_to_ts is null or x.return_date < ((v_to_ts at time zone v_tz)::date + 1))
```

**ممنوع:** `sale_date <= p_to::date` ولا `sale_date < (v_to_date + 1)` — الاتنين
بيحوّلوا بتوقيت الجلسة، مش بتوقيت الشركة.

## الحل طويل المدى (لم يتنفّذ)

توحيد نوع `sale_date` مع باقي أعمدة التاريخ (`date`)، أو توحيد الكل على
`timestamptz`. ده تغيير كبير بيمس كل تقرير وفهرس ومقارنة، ومحتاج خطة ترحيل
منفصلة. لحد ساعتها: القاعدة فوق، ومراجعة أي دالة تقارير جديدة عليها.
