// lib/core/money/latin_digits_formatter.dart
//
// الفلتر الموحّد لكل خانة أرقام في التطبيق (مبلغ، كمية، سعر، خصم، ضريبة…).
//
// بيعمل حاجتين زيادة على `FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))`
// اللي كان مستخدم في أغلب الخانات:
//
// 1. **الأرقام العربية والفارسية بتتحوّل لاتيني** (٠-٩ و۰-۹، والفاصلة العشرية
//    العربية ٫). قبل كده الفلتر القديم كان بيرميها في صمت، فالخانة تبان كأنها
//    مش بتقبل كتابة.
// 2. **الرقم بيتاخد من الزرار اللي اتضغط فعليًا** لو اللوحة بعتت حرف أو رمز
//    مكانه. على ويندوز بلوحة عربي، زرار «1» بيوصل «١» أو حرف عربي أو رمز حسب
//    اللوحة المتسطبة، والكاشير مش المفروض يدوّر على Shift عشان يكتب مبلغ.

import 'package:flutter/services.dart';

import '../input/physical_digit_key.dart';
import 'pasted_number.dart';

class LatinDigitsFormatter extends TextInputFormatter {
  const LatinDigitsFormatter({
    this.allowDecimal = true,
    this.allowNegative = false,
    this.maxDecimals,
    this.extraCharacters = '',
  });

  /// هل الفاصلة العشرية مسموحة في الخانة دي.
  final bool allowDecimal;

  /// هل السالب مسموح (زي خصم أو تسوية).
  final bool allowNegative;

  /// أقصى عدد أرقام بعد الفاصلة، `null` = مفيش حد.
  final int? maxDecimals;

  /// حروف تانية بتعدّي زي ما هي (زي «+» في أرقام التليفون).
  final String extraCharacters;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String replaced =
        substitutePhysicalDigit(oldValue.text, newValue.text);
    final String text = _filter(toLatinDigits(replaced));
    if (text == newValue.text) return newValue;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  String _filter(String input) {
    final StringBuffer out = StringBuffer();
    bool hasDot = false;
    int decimals = 0;
    for (int i = 0; i < input.length; i++) {
      final String char = input[i];
      final int code = char.codeUnitAt(0);
      if (code >= 0x30 && code <= 0x39) {
        if (hasDot && maxDecimals != null) {
          if (decimals >= maxDecimals!) continue;
          decimals++;
        }
        out.write(char);
        continue;
      }
      if (char == '-' && allowNegative && out.isEmpty) {
        out.write(char);
        continue;
      }
      if (char == '.' && allowDecimal && !hasDot) {
        hasDot = true;
        out.write(char);
        continue;
      }
      if (extraCharacters.contains(char)) out.write(char);
    }
    return out.toString();
  }
}

/// لو الحرف اللي وصل للتطبيق مش حرف رقم، وهو جاي من زرار رقم الكاشير داس عليه
/// لسه، بيدّي الرقم بدله بدل ما الحرف يتحط في خانة أرقام.
///
/// بيرجّع النص الجديد (أو نفسه لو مفيش تبديل).
String substitutePhysicalDigit(String oldText, String newText) {
  if (oldText == newText) return newText;
  final int prefix = _commonPrefix(oldText, newText);
  final int suffix = _commonSuffix(oldText, newText, prefix);
  final int insertedEnd = newText.length - suffix;
  if (insertedEnd <= prefix) return newText;
  final String inserted = newText.substring(prefix, insertedEnd);
  if (!inserted.runes.any((int rune) => !_isNumericRune(rune))) return newText;
  final String? digit = PhysicalDigitKey.take();
  if (digit == null) return newText;
  return newText.substring(0, prefix) + digit + newText.substring(insertedEnd);
}

int _commonPrefix(String a, String b) {
  final int max = a.length < b.length ? a.length : b.length;
  int i = 0;
  while (i < max && a.codeUnitAt(i) == b.codeUnitAt(i)) {
    i++;
  }
  return i;
}

int _commonSuffix(String a, String b, int prefix) {
  final int max = (a.length < b.length ? a.length : b.length) - prefix;
  int i = 0;
  while (i < max &&
      a.codeUnitAt(a.length - 1 - i) == b.codeUnitAt(b.length - 1 - i)) {
    i++;
  }
  return i;
}

/// الأرقام (لاتيني أو عربي أو فارسي) والفاصل العشري والسالب: الحاجات دي
/// بتتحوّل أو بتتفلتر بعد كده، مش «حرف غريب».
bool _isNumericRune(int rune) {
  if (rune >= 0x30 && rune <= 0x39) return true;
  if (rune >= 0x0660 && rune <= 0x0669) return true;
  if (rune >= 0x06f0 && rune <= 0x06f9) return true;
  return rune == 0x2e /* . */ || rune == 0x2d /* - */ || rune == 0x066b /* ٫ */;
}
