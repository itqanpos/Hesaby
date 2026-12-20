// lib/core/utils/arabic_search.dart

/// تطبيع نص عربي للبحث: الهمزات والألف والتاء المربوطة والياء والتشكيل
/// والتطويل بتتوحّد، عشان «ارز» تلاقي «أرز» و«فطيره» تلاقي «فطيرة».
///
/// البحث العادي بـ`contains` بيقارن الحروف حرفيًا، فأي اختلاف في الهمزة أو
/// التاء المربوطة بيخلّي النتيجة صفر — والمستخدم مش بيكتب بالرسم اللي في
/// قاعدة البيانات.
String normalizeArabicForSearch(String input) {
  final StringBuffer out = StringBuffer();
  for (final int rune in input.toLowerCase().runes) {
    switch (rune) {
      // أ إ آ ٱ ا → ا
      case 0x0623 || 0x0625 || 0x0622 || 0x0671 || 0x0627:
        out.writeCharCode(0x0627);
      // ى ي → ي
      case 0x0649 || 0x064A:
        out.writeCharCode(0x064A);
      // ة ه → ه
      case 0x0629 || 0x0647:
        out.writeCharCode(0x0647);
      // التطويل
      case 0x0640:
        break;
      // التشكيل (فتحة، ضمة، كسرة، سكون، شدة، تنوين، همزات فوق/تحت)
      case >= 0x064B && <= 0x0655:
        break;
      default:
        out.writeCharCode(rune);
    }
  }
  return out.toString();
}
