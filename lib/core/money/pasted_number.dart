// lib/core/money/pasted_number.dart
//
// قراءة رقم ملزوق في خانة مبلغ أو كمية.
//
// الخانات دي بتفلتر المدخلات على `[0-9.]`، وده بيشيل أي حاجة تانية في صمت:
//   • «١٢٥٠» (أرقام عربية) كانت بتطلع خانة فاضية.
//   • «1 250,50» كانت بتطلع 125050 — مية ضعف.
//   • «-12.50» كانت بتطلع 12.50 موجبة.
// الفلتر لوحده مش مكان الحكم: هو مش عارف إن «1,250» يعنى ألف ومئتين، ولا إن
// «12,50» يعنى اتناشر ونص. فالقاعدة هنا: نحوّل الحروف الرقمية بأمان، وأي فاصل
// غامض بنبلّغ عنه بدل ما نخمّنه. الرقم الغامض بيفضل زي ما هو في الخانة والمستخدم
// هو اللي يصلّحه، ومفيش أي تغيير في الدقة أو التقريب.

/// What was wrong with a pasted number, if anything.
enum NumberPasteIssue {
  /// Digits and at most one decimal point: safe to accept as typed.
  none,

  /// The text contains `,` — could be a thousands separator or a decimal one.
  groupingComma,

  /// The text contains a space — could be a thousands separator.
  space,

  /// More than one `.` — the value is not a number any reader could agree on.
  multipleDecimalPoints,

  /// The text starts with `-`. Money fields here are non-negative, and dropping
  /// the sign silently turned a negative into a positive.
  negativeSign,

  /// Letters, currency symbols, or anything else that is not a digit or a dot.
  unknownCharacters,
}

/// The result of reading one pasted or typed number.
class PastedNumber {
  const PastedNumber({
    required this.normalized,
    required this.issue,
  });

  /// The text with Arabic-Indic and Persian digits mapped to 0-9, and the
  /// Arabic decimal / thousands marks mapped to `.` and `,`. Nothing else is
  /// changed here — no separators are removed and no rounding happens.
  final String normalized;

  final NumberPasteIssue issue;

  bool get isAmbiguous => issue != NumberPasteIssue.none;

  /// A message for the cashier, or null when the value is clean.
  String? get message {
    switch (issue) {
      case NumberPasteIssue.none:
        return null;
      case NumberPasteIssue.groupingComma:
        return 'الرقم فيه فاصلة. اكتبه من غير فواصل، مثال: 1250.00';
      case NumberPasteIssue.space:
        return 'الرقم فيه مسافة. اكتبه من غير مسافات، مثال: 1250.00';
      case NumberPasteIssue.multipleDecimalPoints:
        return 'الرقم فيه أكتر من علامة عشرية.';
      case NumberPasteIssue.negativeSign:
        return 'الأرقام السالبة مش مسموحة في الخانة دي.';
      case NumberPasteIssue.unknownCharacters:
        return 'الخانة دي بتاخد أرقام بس.';
    }
  }
}

const Map<String, String> _digitMap = <String, String>{
  // Arabic-Indic
  '٠': '0', '١': '1', '٢': '2', '٣': '3', '٤': '4',
  '٥': '5', '٦': '6', '٧': '7', '٨': '8', '٩': '9',
  // Extended Arabic-Indic (Persian)
  '۰': '0', '۱': '1', '۲': '2', '۳': '3', '۴': '4',
  '۵': '5', '۶': '6', '۷': '7', '۸': '8', '۹': '9',
  // Arabic separators
  '٫': '.',
  '٬': ',',
  '،': ',',
};

/// Maps digit glyphs and Arabic separators to their Latin equivalents.
///
/// This is the one transformation that cannot be wrong: every one of these
/// characters has exactly one meaning. Nothing is removed.
String toLatinDigits(String input) {
  if (input.isEmpty) return input;
  final StringBuffer buffer = StringBuffer();
  for (final int rune in input.runes) {
    final String char = String.fromCharCode(rune);
    buffer.write(_digitMap[char] ?? char);
  }
  return buffer.toString();
}

/// Reads [raw] and says whether it can be accepted as typed.
PastedNumber readPastedNumber(String raw, {bool allowNegative = false}) {
  final String normalized = toLatinDigits(raw);
  final String trimmed = normalized.trim();

  if (trimmed.isEmpty) {
    return const PastedNumber(normalized: '', issue: NumberPasteIssue.none);
  }

  if (trimmed.startsWith('-') && !allowNegative) {
    return PastedNumber(
      normalized: normalized,
      issue: NumberPasteIssue.negativeSign,
    );
  }

  // Letters, currency symbols, or anything that is not a digit, a dot, a
  // comma, a space or a sign.
  final String withoutAllowed =
      trimmed.replaceAll(RegExp(r'[0-9.,\s\-]'), '');
  if (withoutAllowed.isNotEmpty) {
    return PastedNumber(
      normalized: normalized,
      issue: NumberPasteIssue.unknownCharacters,
    );
  }

  // A minus anywhere but the first character is not a number either.
  if (trimmed.contains('-') && trimmed.indexOf('-') != 0) {
    return PastedNumber(
      normalized: normalized,
      issue: NumberPasteIssue.unknownCharacters,
    );
  }

  if (trimmed.contains(',')) {
    return PastedNumber(
      normalized: normalized,
      issue: NumberPasteIssue.groupingComma,
    );
  }
  if (trimmed.contains(RegExp(r'\s'))) {
    return PastedNumber(
      normalized: normalized,
      issue: NumberPasteIssue.space,
    );
  }
  if ('.'.allMatches(trimmed).length > 1) {
    return PastedNumber(
      normalized: normalized,
      issue: NumberPasteIssue.multipleDecimalPoints,
    );
  }

  return PastedNumber(normalized: trimmed, issue: NumberPasteIssue.none);
}
