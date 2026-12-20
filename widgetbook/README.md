# Widgetbook — كتالوج مكوّنات حسابي

تطبيق Flutter منفصل بيعرض مكوّنات التطبيق الحقيقية بحالاتها (فاضي/مليان/خطأ)
من غير بيانات. **مش بيتنشر ومش جزء من التطبيق** ولا من الـCI.

## التشغيل

```bash
cd widgetbook
flutter pub get
flutter run -d chrome      # أو أي جهاز
```

## إضافة مكوّن

1. اعمل ملف في `widgetbook/lib/use_cases/<name>_use_cases.dart`.
2. عرّف `@UseCase`/`WidgetbookComponent` بحالاته.
3. سجّله في `main.dart` جوه `directories`.

القاعدة: الكتالوج بيستورد المكوّن من `package:hesabi/...` — مفيش نسخ من الكود.
