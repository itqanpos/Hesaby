// lib/core/text/arabic_search.dart
//
// تطبيع عربي للبحث + مطابقة «هيكل» الكلمة.
//
// المشكلة: البحث كان `ilike` حرفي على الاسم، فـ«بسكوت» مالقاش «بسكويت»،
// و«احمد» مالقاش «أحمد»، و«سكر» مالقاش «سكّر».
//
// الحل هنا في طبقتين:
//   1. تطبيع: أ/إ/آ/ٱ → ا · ة → ه · ى → ي · ؤ → و · ئ → ي · شيل التشكيل
//      والتطويل · توحيد المسافات · lowercase للاتيني.
//   2. هيكل: بعد التطبيع نشيل حروف العلة (ا/و/ي/ه) والمسافات، فـ«بسكوت»
//      و«بسكويت» الاتنين هيكلهم «بسكت».
//
// الملف ده Dart خالص (مفيش Flutter) عشان يتست من غير ودجتس.

/// ترتيب المطابقة: الأقل رقم = نتيجة أولى.
enum ArabicMatchRank {
  /// الاسم بيبدأ بالكلمة (بعد التطبيع).
  prefix,

  /// الكلمة في أي مكان من الاسم.
  contains,

  /// هيكل الاسم فيه هيكل الكلمة (حروف ناقصة/زيادة).
  skeleton,

  /// الكود أو الباركود.
  code,

  /// مفيش مطابقة.
  none,
}

/// تطبيع النص العربي للبحث.
///
/// بيشتغل على أي نص (اسم صنف، كود، استعلام) عشان الطرفين يتقارنوا بنفس
/// القواعد.
String normalizeArabicForSearch(String input) {
  if (input.isEmpty) return '';

  final StringBuffer out = StringBuffer();
  for (final int rune in input.runes) {
    // التشكيل والتطويل: علامات حركة وتنوين وشدة وسكون وألف خنجرية وتطويل.
    if (_isDiacriticOrTatweel(rune)) continue;

    switch (rune) {
      case 0x0623: // أ
      case 0x0625: // إ
      case 0x0622: // آ
      case 0x0671: // ٱ
        out.writeCharCode(0x0627); // ا
        break;
      case 0x0629: // ة
        out.writeCharCode(0x0647); // ه
        break;
      case 0x0649: // ى
      case 0x0626: // ئ
        out.writeCharCode(0x064A); // ي
        break;
      case 0x0624: // ؤ
        out.writeCharCode(0x0648); // و
        break;
      default:
        out.writeCharCode(rune);
    }
  }

  // مسافات زيادة + lowercase للاتيني.
  return out
      .toString()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
}

/// هيكل الكلمة: التطبيع ثم شيل حروف العلة والمسافات.
///
/// «بسكوت» → «بسكت» · «بسكويت» → «بسكت» · «أحمد» → «حمد».
String arabicSearchSkeleton(String normalized) {
  final StringBuffer out = StringBuffer();
  for (final int rune in normalized.runes) {
    switch (rune) {
      case 0x0627: // ا
      case 0x0648: // و
      case 0x064A: // ي
      case 0x0647: // ه
        continue;
      case 0x0020: // مسافة
        continue;
      default:
        out.writeCharCode(rune);
    }
  }
  return out.toString();
}

bool _isDiacriticOrTatweel(int rune) {
  // U+0640 تطويل
  if (rune == 0x0640) return true;
  // U+064B..U+065F تشكيل وتنوين وشدة وسكون
  if (rune >= 0x064B && rune <= 0x065F) return true;
  // U+0670 ألف خنجرية
  if (rune == 0x0670) return true;
  // U+06D6..U+06ED علامات قرآنية/وقف
  if (rune >= 0x06D6 && rune <= 0x06ED) return true;
  return false;
}

/// نص جاهز للمطابقة: الاسم والكود مطبّعين، والهيكل محسوب مرة واحدة.
///
/// الحساب بيتم مرة واحدة عند تحميل الأصناف، مش مع كل حرف بيكتبه الكاشير.
class ArabicSearchText {
  ArabicSearchText({required String name, String? code})
      : normalizedName = normalizeArabicForSearch(name),
        normalizedCode = normalizeArabicForSearch(code ?? ''),
        _skeleton = arabicSearchSkeleton(normalizeArabicForSearch(name));

  final String normalizedName;
  final String normalizedCode;
  final String _skeleton;

  /// هيكل الاسم (للاستخدام في الاختبارات والتشخيص).
  String get skeleton => _skeleton;

  /// ترتيب مطابقة [query] (الاستعلام لازم يكون مطبّع مسبقًا).
  ArabicMatchRank rank(String normalizedQuery, String querySkeleton) {
    if (normalizedQuery.isEmpty) return ArabicMatchRank.none;

    if (normalizedName.startsWith(normalizedQuery)) {
      return ArabicMatchRank.prefix;
    }
    if (normalizedName.contains(normalizedQuery)) {
      return ArabicMatchRank.contains;
    }
    if (querySkeleton.isNotEmpty && _skeleton.contains(querySkeleton)) {
      return ArabicMatchRank.skeleton;
    }
    if (normalizedCode.contains(normalizedQuery)) {
      return ArabicMatchRank.code;
    }
    return ArabicMatchRank.none;
  }
}
