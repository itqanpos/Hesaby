# تقفيل حرّاس `current_setting` — ٢٥ ديسمبر ٢٠٢٦

سجل دائم لجولة تحويل الحرّاس اللي كانت بتقرا إعدادات جلسة (`app.*` / `hesaby.*`)
إلى **علامات مرتبطة بالترانزاكشن** (`public.hesaby_guard_marks`).

## المشكلة اللي اتقفلت

`current_setting('app.flag', true)` بيقرا قيمة الجلسة. أي عميل `authenticated`
بيقدر يعمل `set_config('app.flag', 'off', true)` **قبل** أي نداء، والقيمة دي بتوصل
للدالة زي ما هي. يعني الحرّاس اللي كانت بتتحكم في **سعر البيع تحت التكلفة** و**تعديل
فاتورة مؤكدة من غير صلاحية** كانت **قابلة للتزوير من العميل نفسه**.

`current_user` مش بيفرق: جوه أي `SECURITY DEFINER` بتبقى `postgres`، ودور الجلسة
بيفضل `authenticated` حتى في الدوال الشرعية — فمفيش طريقة تفرّق عميل عن دالة من
داخل الدالة. الحل الوحيد السليم: **صف إيصال مربوط بـ`pg_current_xact_id()`**،
والعملاء مالهمش عليه أي `grant` ولا `policy`.

## الحالة النهائية

| المفتاح | الدالة | الحالة |
|---|---|---|
| `hesaby.cash_shift_guard` | `trg_cash_transactions_require_open_shift` | مقفول (علامة `cash_shift_guard`) |
| `app.price_guard` | `assert_sale_pricing` · `enforce_sale_item_price_guard` | مقفول في `202612252200` |
| `app.sale_created_here` | `guard_sale_permissions` · `recompute_sale_balance_snapshot` | مقفول في `202612252200` |
| `app.actor_kind` | `admin_audit` | **متأجل بقرار** — مش باب فلوس ولا صلاحية |
| `app.approved_by_email` | `admin_audit` | **متأجل بقرار** — مش باب فلوس ولا صلاحية |
| `app.client_uuid` | `set_client_uuid_from_context` | **متأجل بقرار** — مش باب فلوس ولا صلاحية |

**النتيجة: صفر مفتاح `current_setting` بيتحكم في فلوس أو صلاحيات.**

## التلاتة المؤجلين — ليه وامتى نرجع لهم

1. **`app.actor_kind` / `app.approved_by_email`** في `admin_audit`: القيمتين بيتكتبوا
   في صف سجل التدقيق (`actor_kind = 'automation'`، و`approved_by_email`).
   **مش بيتحكم بيهم في أي قرار** — مفيش `if` بيسمح أو يمنع بسببهم.
   اللي بيفضل: عميل `authenticated` يقدر يزوّر **نسبة** الحركة في السجل
   (`automation` أو إيميل حد تاني). يعني **مشكلة نزاهة سجل، مش صلاحية**.
   **الرجوع:** بعد الإطلاق — التحويل لعلامة `actor_origin` + تسجيل `approved_by`
   من هوية JWT نفسها مش من إعداد جلسة.
2. **`app.client_uuid`** في `set_client_uuid_from_context`: منع تكرار الإدخال
   (idempotency). أسوأ حالة لو اتزوّر: صف مكرر أو صف واحد بيتفهم كإعادة إرسال.
   **مش باب فلوس ولا صلاحية.**
   **الرجوع:** بعد الإطلاق — العمود `client_uuid` موجود على `sales`؛ البديل
   `pg_current_xact_id()` + قيد فريد على `(company_id, client_uuid)`.

## طريقة الجولة (تتكرر زي ما هي)

المسح الأول ضلّل: أسماء المفاتيح القديمة لسه مكتوبة **في تعليقات** جوه الدوال
المترحّلة، فطلعت في `pg_proc.prosrc`. لازم يتشال سطور التعليقات الأول:

```sql
with f as (
  select p.proname, string_agg(l, E'\n') as code
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace,
       regexp_split_to_table(p.prosrc, E'\n') l
  where n.nspname = 'public' and l !~ '^\s*--'
  group by p.proname)
select proname, m[1] as key
from f, regexp_matches(code, 'current_setting\(''((?:app|hesaby)\.[a-z_]+)''', 'g') m
order by 2, 1;
```

## الأدلة الحية اللي اتاخدت على الحي (٢٥ ديسمبر)

- **حارس السعر:** كاشير + `set_config('app.price_guard','off',true)` + بند بسعر ٥
  وتكلفته ٢٠ → `PRICE_BELOW_FLOOR` من `assert_sale_item_price_floor`.
  (ملاحظة: `owner`/`admin`/`manager` مسموح لهم بالنزول تحت الحد — خصم/تصفية —
  فالتست لازم يكون بكاشير.)
- **العلامة نفسها:** كـ`authenticated` → `permission denied for function hesaby_guard_mark`
  و`permission denied for table hesaby_guard_marks`. الجدول عليه `service_role` و`postgres` بس.
- **تعديل الفاتورة:** كاشير منزوع منه `sales.edit` + `set_config('app.sale_created_here', ...)`
  برقم فاتورة مؤكدة → `تعديل فاتورة مسحوب من حسابك (sales.edit)` من
  `guard_sale_permissions`. **نفس الرفض بالحرف** من غير العلامة.
- **`cash_report_totals`:** زي خط الأساس بالحرف `(0, 5305.00, 745.00, 4560.00, 16, 5285.00, 745.00, 20.00, 0)`.

## ملاحظة مفتوحة (مش من الجولة دي)

`_custody_main_treasury(p_company_id)` بتقرا:

```sql
select id into v_id from treasuries where company_id = p_company_id and kind = 'main' limit 1;
```

`limit 1` **من غير `order by`** — لو شركة بقى عندها أكتر من خزنة `kind='main'`،
التحويل ممكن يقرا خزنة غير اللي الفلوس فيها.

**الأرقام وقت الفحص (٢٥ ديسمبر ١٣:١٦):** صفر شركة عندها أكتر من خزنة رئيسية —
٩ خزائن رئيسية في ٩ شركات، وشركة المالك (`b81c68cb`) عندها واحدة برصيد **٧,٣١١.٠٥**.
فالمخاطرة كامنة مش واقعة.

**حدّ الإصلاح:** `_custody_main_treasury` بتفترض خزنة رئيسية واحدة لكل شركة. لو الشركة
بقت أكتر من واحدة، الحل الصح إن الدوال تاخد `treasury_id` صريح من المستدعي، مش
`order by` أحسن. `order by created_at, id` (في `202612252300`) بيخلّي الاختيار **حتمي**
بس — مش بيحل تعدّد الخزائن. وفهرس فريد على `kind='main'` **مترفض**: ده قيد بيزنس بيمنع
خزنة رئيسية لكل فرع، وقرار المنتج ليه. ومفيش قيد بيمنع خزنة رئيسية تانية (`treasuries_unique_name_per_company` على
الاسم، و`treasuries_cash_account_unique` على الحساب). المطبّق: `order by created_at, id` في `202612252300_custody_main_treasury_order`.
