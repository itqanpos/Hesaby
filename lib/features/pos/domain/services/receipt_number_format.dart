// lib/features/pos/domain/services/receipt_number_format.dart

import '../../../../core/money/money_format.dart';

/// Number formatting shared by the receipt builders (ESC/POS and PDF).
///
/// Kept free of Flutter and PDF imports so it can be unit-tested directly.
abstract final class ReceiptNumberFormat {
  /// Formats an amount as `1,250.50 <currency>`.
  ///
  /// **دايماً منزلتين عشريتين**: `32` بتطلع `32.00` مش `32`. كان ده سبب
  /// إن الإيصال المطبوع كان بيوري المبالغ من غير كسور ولا رمز عملة
  /// (باج اتشاف في مراجعة إيصال 80مم).
  ///
  /// الشغل الفعلي في [MoneyFormat] عشان الـPDF والتقارير يستخدموا نفس
  /// الكود بالحرف.
  static String money(double value, {required String currency}) =>
      MoneyFormat.money(value, currency: currency);

  /// Formats a quantity: whole numbers without decimals, otherwise two.
  static String quantity(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  /// Inserts a comma every three digits in an integer string.
  /// Accepts an optional leading minus sign.
  static String thousands(String intStr) {
    final bool negative = intStr.startsWith('-');
    final String digits = negative ? intStr.substring(1) : intStr;
    final StringBuffer buf = StringBuffer();
    if (negative) buf.write('-');
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(digits[i]);
    }
    return buf.toString();
  }
}
