# ملاحظات تشغيل — حسابي

حاجات اتعلمناها بالتنفيذ على قاعدة الإنتاج، وبتتكرر. مش قرارات تصميم ولا شرح
معمارية — دي خطوات بتتنسى وبتوجع.

## إنشاء مستخدم بـSQL مباشر

مستخدمين بيتعملوا بـ`insert into auth.users` مباشرة (زي حسابات اختبار أو
مستخدمين لفريق الجودة) لازم تتعمل لهم أعمدة GoTrue على **سلسلة فاضية**، مش
`NULL`:

```sql
update auth.users
set confirmation_token          = coalesce(confirmation_token, ''),
    recovery_token              = coalesce(recovery_token, ''),
    email_change                = coalesce(email_change, ''),
    email_change_token_new      = coalesce(email_change_token_new, ''),
    email_change_token_current  = coalesce(email_change_token_current, ''),
    reauthentication_token      = coalesce(reauthentication_token, ''),
    phone_change                = coalesce(phone_change, ''),
    phone_change_token          = coalesce(phone_change_token, ''),
    email_change_confirm_status = coalesce(email_change_confirm_status, 0)
where email = '<email>';
```

من غير كده الدخول بيرجع **`Database error querying schema`** (HTTP 500) وانت
مش فاهم ليه: الباسورد صح، والمستخدم موجود، والبروفايل اتعمل.

كمان:

- `encrypted_password` بيتحسب بـ`extensions.crypt(:'pw', extensions.gen_salt('bf'))`
  — `pgcrypto` في سكيما `extensions` مش `public`.
- `email_confirmed_at` لازم يكون متسجل، وإلا الدخول بيرفض.
- `confirmed_at` **عمود generated** — مينفعش يتكتب، أي `update` عليه بيفشل.
- `auth.identities` لازم يكون فيه صف `provider = 'email'` لنفس المستخدم.
- البروفايل (`public.profiles`) بيتعمل لوحده من تريجر `on_auth_user_created`،
  فمش محتاج تكتبه.
- **التحقق النهائي مش الصف في الجدول**: جرّب دخول حقيقي على
  `POST /auth/v1/token?grant_type=password` بالـanon key، ولازم يرجع 200
  ومعاه `access_token`. مستخدم سليم في الجداول ومش قادر يدخل حصل فعلاً.

## تعديل بيانات شركة عشان حد يوصل

سقف المستخدمين في `companies.max_users` بيتفرض بتريجر
`trg_enforce_company_member_limit`، ورسالته `company_user_limit_reached`.
لو شركة اختبار محتاجة عضو زيادة، رفع `max_users` بتاع **الشركة دي بس** تعديل
بيانات شركة، ولازم يتقال صريح وقت ما يحصل — مش إعداد تقني عابر.

حصل مرة: «شركة اختبار — Instinct» كان `max_users = 3` وفيها 4 أعضاء نشطين،
فرفعته لـ5 عشان يتحط مالك جديد لطارق (19 ديسمبر 2026). باقي الشركات ما اتلمستش.
