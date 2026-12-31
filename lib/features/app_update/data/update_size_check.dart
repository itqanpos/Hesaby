// lib/features/app_update/data/update_size_check.dart
//
// فحص حجم الملف اللي اتنزّل — منطق خالص عشان يتختبر من غير شبكة ولا ملفات.
//
// الحجم المسجّل في `app_releases.file_size_bytes` **تقدير** بيتكتب وقت
// النشر، والـAPK بيتعاد توقيعه بعد البناء فحجمه بيتغيّر شوية. فمينفعش الرقم
// ده يمنع التحديث: اللي يهم إن الملف **مش ناقص**.
//
// القاعدة:
//   • طول الملف اللي الخادم بيقوله (Content-Length) هو المرجع.
//   • لو الخادم مابعتش طول، الحجم المسجّل بيبقى حد أدنى بس.
//   • ملف أكبر من المتوقع = مقبول (الملف اتغيّر بعد ما اتسجل الحجم).
//   • ملف أصغر = ناقص، والرسالة بتقول الرقمين.

/// رسالة الخطأ، أو null لو الملف كامل.
String? downloadSizeError({
  required int received,
  int? serverTotal,
  int? expectedBytes,
}) {
  if (received <= 0) {
    return 'الملف نزل فاضي. جرّب التنزيل تاني.';
  }

  final int? minimum = (serverTotal != null && serverTotal > 0)
      ? serverTotal
      : (expectedBytes != null && expectedBytes > 0 ? expectedBytes : null);
  if (minimum == null) return null;

  if (received < minimum) {
    return 'الملف ناقص ($received من $minimum بايت). جرّب التنزيل تاني.';
  }
  return null;
}
