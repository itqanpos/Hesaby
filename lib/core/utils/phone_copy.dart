// lib/core/utils/phone_copy.dart

/// بيجهّز رقم التليفون للنسخ: أرقام لاتينية بس، من غير مسافات ولا شرطات.
///
/// الرقم على الشاشة ممكن يكون مكتوب بأرقام عربي-هندية (٠١٠...) أو فيه مسافات
/// وشرطات زي «0100-000-0000»، ولصقه في واتساب أو في خانة تانية بالشكل ده
/// بيفشل. النسخ بيطلع الأرقام بس، وعلامة + لو الرقم دولي.
///
/// لو مفيش أي رقم في النص، بيرجع نص فاضي — والزرار مش بيظهر أصلًا في الحالة دي.
String phoneForClipboard(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';

  final StringBuffer digits = StringBuffer();
  bool plus = false;
  bool seenDigit = false;

  for (final int rune in raw.runes) {
    final int? digit = _latinDigit(rune);
    if (digit != null) {
      digits.write(digit);
      seenDigit = true;
      continue;
    }
    // علامة + في الأول بس، وقبل أي رقم.
    if (!seenDigit && !plus && (rune == 0x2B /* + */ || rune == 0xFF0B /* ＋ */)) {
      plus = true;
    }
  }

  if (!seenDigit) return '';
  return plus ? '+$digits' : digits.toString();
}

/// بيرجّع الرقم اللاتيني المقابل، أو null لو الحرف مش رقم.
int? _latinDigit(int rune) {
  // 0-9
  if (rune >= 0x30 && rune <= 0x39) return rune - 0x30;
  // ٠-٩ عربي-هندي
  if (rune >= 0x0660 && rune <= 0x0669) return rune - 0x0660;
  // ۰-۹ فارسي/أوردو
  if (rune >= 0x06F0 && rune <= 0x06F9) return rune - 0x06F0;
  return null;
}

/// بيرجّع الرقم جاهز للعرض جوه نص عربي: الأرقام محفوظة بترتيبها.
///
/// من غير العزل ده، محرك الـbidi بيفصل الرقم عند المسافات والشرطات ويعيد
/// ترتيب الأجزاء من اليمين للشمال، فـ«0100 123 4567» بيتقري «4567 123 0100»
/// — والتاجر بياخد الرقم غلط وهو بيتكلم في التليفون.
///
/// `\u2066` (LRI) و`\u2069` (PDI) بيعزلوا الرقم كوحدة LTR جوه السطر العربي،
/// والنص نفسه بيفضل زي ما هو.
String phoneForDisplay(String? raw) {
  final String text = (raw ?? '').trim();
  if (text.isEmpty) return '';
  return '\u2066$text\u2069';
}
