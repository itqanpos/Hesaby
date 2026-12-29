// lib/core/money/number_input_formatter.dart

import 'package:flutter/services.dart';

import 'latin_digits_formatter.dart';
import 'pasted_number.dart';

/// A formatter for money and quantity fields that cannot silently change what
/// was pasted.
///
/// Two cases, and only two:
/// * **Clean input** (digits and at most one dot, after mapping Arabic-Indic
///   digits): accepted as typed, exactly like the old
///   `FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))`, except that
///   «١٢٥٠» now arrives as «1250» instead of an empty field.
/// * **Ambiguous input** (a comma, a space, two dots, a minus sign, letters):
///   the text is left as it is — only digit glyphs are mapped — so the cashier
///   sees exactly what was pasted, and the field shows the message from
///   [PastedNumber.message]. Nothing is guessed, nothing is rounded, nothing
///   is removed.
///
/// The widget reads the same [readPastedNumber] on every change to decide
/// whether to show that message, so the formatter and the message can never
/// disagree.
class PasteSafeNumberInputFormatter extends TextInputFormatter {
  const PasteSafeNumberInputFormatter({this.allowNegative = false});

  /// Whether a leading `-` is a valid part of this field. When false, a pasted
  /// minus is reported instead of being silently dropped.
  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // لو اللوحة بعتت حرف أو رمز مكان الرقم اللي الكاشير داس عليه (لوحة عربي
    // على ويندوز)، بنحط الرقم الصح بدله قبل أي حاجة تانية: إحنا عارفين هو داس
    // على أنهي زرار، فمفيش تخمين هنا.
    final String replaced =
        substitutePhysicalDigit(oldValue.text, newValue.text);
    if (replaced != newValue.text) {
      newValue = TextEditingValue(
        text: replaced,
        selection: TextSelection.collapsed(offset: replaced.length),
      );
    }

    // نص لسه بيتكوّن من لوحة المفاتيح (IME): إعادة كتابة القيمة وسط التكوين
    // بتلغي التكوين، فالحرف ما بيتثبتش أصلًا — على الويب بلوحة عربية خانة
    // المبلغ بتبان كأنها مش بتقبل كتابة، وباقي الخانات العادية (اللي بتستخدم
    // FilteringTextInputFormatter) بتشتغل عادي.
    //
    // بنسيب التكوين يخلص، والتطبيع بيحصل بعد كده (أول تعديل بعد التكوين)
    // ووقت الحفظ كمان (`readPastedNumber`).
    if (newValue.composing.isValid) {
      return newValue;
    }

    final PastedNumber read =
        readPastedNumber(newValue.text, allowNegative: allowNegative);

    if (read.isAmbiguous) {
      // Keep what the user pasted, only with Latin digit glyphs, so the field
      // and the message agree about what is on screen.
      if (read.normalized == newValue.text) return newValue;
      return TextEditingValue(
        text: read.normalized,
        selection: TextSelection.collapsed(offset: read.normalized.length),
      );
    }

    // Clean: keep digits and a single dot, as the old formatter did. A leading
    // minus survives only where the field allows a negative value.
    final String digitsAndDots = read.normalized
        .replaceAll(allowNegative ? RegExp(r'[^0-9.\-]') : RegExp(r'[^0-9.]'), '');
    if (digitsAndDots == newValue.text) return newValue;
    return TextEditingValue(
      text: digitsAndDots,
      selection: TextSelection.collapsed(offset: digitsAndDots.length),
    );
  }
}
