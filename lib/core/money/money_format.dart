// lib/core/money/money_format.dart

import '../utils/formatters.dart';

/// الشكل الواحد الوحيد لأي مبلغ بيتطبع في مستند أو إيصال.
///
/// **ليه الملف ده موجود**
/// ----------------------
/// كان فيه أكتر من فورمات للمبلغ: واحد بيطلّع `32` لما الكسر صفر، وواحد
/// بيطلّع `32.00`، والتالت بيطلّع `32.00 ج.م`. النتيجة إن نفس الفاتورة
/// بتطلع بشكلين مختلفين حسب المستند. هنا بقى فيه مصدر واحد:
///
/// * **دايماً منزلتين عشريتين** — `32.00` مش `32`.
/// * **رمز العملة بيتطبع** إلا لو إعداد الشركة «رمز العملة» مقفول، أو
///   الشاشة/المستند طلب غير كده صريح.
/// * فاصل الآلاف في الجزء الصحيح بس.
/// * مبلغ بيتقرّب لصفر ما يطلعش `-0.00`.
///
/// الملف نقي Dart (من غير Flutter ولا PDF) عشان الاختبارات تشتغل عليه
/// مباشرة، وعشان كل من `ReceiptNumberFormat` و`PdfSharedFormat` يفوّضوا
/// عليه بدل ما كل واحد يبني فورمات لوحده.
abstract final class MoneyFormat {
  /// `1,250.50 ج.م` — أو `1,250.50` لو [showCurrency] = false.
  ///
  /// [currency] افتراضياً فاضي؛ اللي بيستخدم الملف بيحدد الرمز بنفسه
  /// (المستندات بتقرأه من `AppFormatters.currencySymbol`).
  ///
  /// [showCurrency] لو ما اتحطش، بيتبع إعداد «رمز العملة» في إعدادات
  /// الشركة ([AppFormatters.showCurrencySymbol]) — عشان كل مستند يتبع
  /// الإعداد من غير ما كل باني يمرّره بنفسه.
  static String money(
    double value, {
    String currency = '',
    bool? showCurrency,
  }) {
    final String num = plain(value);
    if (!(showCurrency ?? AppFormatters.showCurrencySymbol)) return num;
    final String symbol = currency.trim();
    return symbol.isEmpty ? num : '$num $symbol';
  }

  /// `1,250.50` — من غير رمز عملة، ودايماً منزلتين عشريتين.
  static String plain(double value) {
    final double abs = value.abs();
    final String raw = abs.toStringAsFixed(2);
    // قيمة صغيرة جداً بتتقرب لصفر: ما ينفعش تطلع `-0.00`.
    final bool negative = value < 0 && raw != '0.00';

    final int dot = raw.indexOf('.');
    final String intPart = raw.substring(0, dot);
    final String decPart = raw.substring(dot);

    final StringBuffer buf = StringBuffer();
    if (negative) buf.write('-');
    for (int i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
      buf.write(intPart[i]);
    }
    buf.write(decPart);
    return buf.toString();
  }

  /// فاصل آلاف على عدد صحيح (بيستخدم في العدّادات مش المبالغ).
  static String thousands(String intStr) {
    final bool negative = intStr.startsWith('-');
    final String digits = negative ? intStr.substring(1) : intStr;
    final StringBuffer buf = StringBuffer();
    if (negative) buf.write('-');
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    return buf.toString();
  }
}
