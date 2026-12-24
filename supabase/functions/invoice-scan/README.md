# invoice-scan

قراءة فاتورة مورد من صورة. التطبيق (شاشة المشتريات → «صوّر فاتورة») بيبعت
الصورة بجلسة المستخدم، والدالة بتنادي Gemini وترجّع JSON.

**المفتاح هنا فقط.** مفيش مفتاح في التطبيق ولا في `--dart-define`: أي مفتاح
في بيلد الويب بيتكتب جوّه `main.dart.js`، وفي الـAPK بيتقرا من الملف.

## اللي ديفوبس بينفذه

1. سر المفتاح (مرة واحدة، من جهاز موثوق — المفتاح مش بيتكتب في أي ملف ولا شات):

   ```
   supabase secrets set GEMINI_API_KEY=... --project-ref <ref>
   ```

2. الجدول اللي بيعدّ الاستهلاك:

   ```
   supabase db push          # أو تنفيذ supabase/migrations/202612240003_invoice_scan_calls.sql
   ```

3. نشر الدالة:

   ```
   supabase functions deploy invoice-scan --project-ref <ref>
   ```

4. تأكيد إن الأسرار موجودة (بدون طباعة القيمة):

   ```
   supabase secrets list --project-ref <ref> | grep GEMINI_API_KEY
   ```

## العقد

الطلب (POST، `Authorization: Bearer <user JWT>`):

```json
{ "image_base64": "...", "mime_type": "image/jpeg" }
```

الرد الناجح `200`:

```json
{ "ok": true, "invoice": { "supplier_name": {"value": "...", "confidence": 0.9}, ... } }
```

الفشل: `{ "ok": false, "error": "..." }` مع `400/401/413/422/429/503`.

| الحالة | المعنى | اللي المستخدم بيشوفه |
| --- | --- | --- |
| 401 | مفيش جلسة | «مقدرتش أقرا الفاتورة — كمّلها بإيدك» |
| 413 | صورة أكبر من 4 ميجا | نفس الرسالة |
| 422 | الموديل مردّش JSON مفهوم | نفس الرسالة |
| 429 | تعدّى 20 قراءة في الدقيقة | نفس الرسالة |
| 503 | `GEMINI_API_KEY` مش متظبّط | نفس الرسالة |

## الحدود

- أقصى حجم صورة: 4 ميجا بايت (بعد فك base64). التطبيق بيصغّر الصورة قبل الرفع.
- أقصى 20 قراءة في الدقيقة لكل مستخدم (جدول `invoice_scan_calls`).
- الموديلات بالترتيب: `gemini-3.8-flash` ثم `gemini-3.5-flash-lite` عند 503/429.

## التراجع

- الدالة: `supabase functions delete invoice-scan --project-ref <ref>`.
- الجدول: `supabase/rollbacks/ROLLBACK_202612240003_invoice_scan_calls.sql`.
