// lib/core/utils/arabic_count.dart

/// صيغ العدد بالعربي.
///
/// العربي مش بيجمع على قاعدة واحدة: واحد «صنف واحد»، اتنين «صنفين»، من ٣ لـ١٠
/// «أصناف»، وفوق كده «صنفًا». قبل كده العدّادات كانت بتكتب «1 أصناف · 1
/// وحدات»، ودي غلط في كل حالة.
class ArabicNoun {
  const ArabicNoun({
    required this.one,
    required this.two,
    required this.few,
    required this.many,
    required this.hundred,
  });

  /// «صنف واحد»
  final String one;

  /// «صنفين»
  final String two;

  /// «أصناف» (٣ إلى ١٠)
  final String few;

  /// «صنفًا» (١١ إلى ٩٩)
  final String many;

  /// «صنف» (١٠٠ وأكتر)
  final String hundred;

  static const ArabicNoun product = ArabicNoun(
    one: 'صنف واحد',
    two: 'صنفين',
    few: 'أصناف',
    many: 'صنفًا',
    hundred: 'صنف',
  );

  static const ArabicNoun unit = ArabicNoun(
    one: 'وحدة واحدة',
    two: 'وحدتين',
    few: 'وحدات',
    many: 'وحدة',
    hundred: 'وحدة',
  );
}

/// «صنف واحد» / «صنفين» / «٣ أصناف» / «١١ صنفًا» / «١٠٠ صنف».
String arabicCount(int count, ArabicNoun noun) {
  if (count == 1) return noun.one;
  if (count == 2) return noun.two;

  final int n = count.abs();
  final int mod100 = n % 100;

  if (mod100 >= 3 && mod100 <= 10) return '$count ${noun.few}';
  if (mod100 >= 11 && mod100 <= 99) return '$count ${noun.many}';
  if (n == 0) return '0 ${noun.hundred}';
  return '$count ${noun.hundred}';
}

/// كمية بوحدة قد تكون كسرية (٢.٥ كجم).
///
/// الكسر مالوش صيغة جمع في العربي، فبيكتب بالوحدة المفردة: «2.5 وحدة».
String arabicQuantity(double value, ArabicNoun noun) {
  final bool whole = value == value.roundToDouble();
  if (!whole) {
    final String text = value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    return '$text ${noun.hundred}';
  }
  return arabicCount(value.round(), noun);
}
