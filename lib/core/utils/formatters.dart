// lib/core/utils/formatters.dart

import 'package:intl/intl.dart';

import '../money/app_currency.dart';

/// Centralised number, currency and date formatters used across the app.
///
/// **Why this file exists**
/// -----------------------
/// Every screen in Hesabi must display numbers with **Latin digits**
/// (0–9), even though the UI is Arabic. The `intl` package defaults to
/// Arabic-Indic digits when the locale is `ar_EG`, so we always build the
/// `NumberFormat` / `DateFormat` instances against `en_US` — the layout
/// stays Arabic because the *labels* are Arabic; only the digits are
/// Latin.
///
/// Centralising the formats here guarantees:
/// * The same currency symbol and decimal places everywhere.
/// * The same 12-hour time style with ص / م markers.
/// * A single place to change when a future requirement arrives.
abstract final class AppFormatters {
  // ---------------------------------------------------------------------------
  // Money
  // ---------------------------------------------------------------------------

  /// كود العملة الحالية للشركة، ورمزها. `HesabiApp` بيضبطهم لما الشركة
  /// تتحمّل، فكل رقم في التطبيق بيتحرّك مع إعداد العملة بدل ما يكون
  /// «ج.م» مكتوب بالإيد في كل شاشة.
  static String _currencyCode = AppCurrency.fallbackCode;
  static String get currencyCode => _currencyCode;

  /// رمز العملة الخام (`ج.م`) — بيتستخدم في اللابلات اللي بتسمّي الوحدة،
  /// زي «الهدف الشهري (ج.م)»، وبيظهر دايمًا مهما كان إعداد العرض.
  static String get currencySymbol => AppCurrency.symbolOf(_currencyCode);

  static void setCurrencyCode(String? code) {
    _currencyCode = AppCurrency.normalize(code);
  }

  // ---------------------------------------------------------------------------
  // إظهار رمز العملة (إعداد الشركة)
  // ---------------------------------------------------------------------------

  /// إعداد «رمز العملة» في «إعدادات الشركة». لما يكون مقفول، المبالغ
  /// بتتعرض أرقام بس في الشاشات والطباعة. القيمة المحفوظة في القاعدة ما
  /// بتتغيّرش؛ اللي بيتغيّر هو العرض.
  static bool _showCurrencySymbol = true;
  static bool get showCurrencySymbol => _showCurrencySymbol;

  static void setShowCurrencySymbol(bool? value) {
    _showCurrencySymbol = value ?? true;
  }

  /// الرمز لما الإعداد مفعّل، وفاضي لما يكون مقفول — للحقول اللي بتاخد
  /// الرمز لوحده (زي `suffixText` في حقول المبالغ).
  static String get amountSymbol => _showCurrencySymbol ? currencySymbol : '';

  /// لاحقة المبلغ: « ج.م» أو فاضي — للنصوص اللي بتتكتب بالإيد.
  static String get amountSuffix => _showCurrencySymbol ? ' $currencySymbol' : '';

  /// الرمز بالشكل اللي `NumberFormat.currency` بياخده: الرمز ومسافة بعده،
  /// أو فاضي لما الإعداد مقفول. (نمط en_US بيحط الرمز قبل الرقم.)
  static String get amountPrefix => _showCurrencySymbol ? '$currencySymbol ' : '';

  /// لابل بيسمّي الوحدة: «المبلغ (ج.م)» أو «المبلغ» لما الرمز مقفول.
  static String withCurrencyUnit(String label) =>
      _showCurrencySymbol ? '$label ($currencySymbol)' : label;

  static String? _moneySymbol;
  static bool? _moneyShowSymbol;
  static NumberFormat? _moneyFormat;

  /// `NumberFormat` مبني على رمز العملة الحالية وحالة إظهاره، وبيتعاد
  /// بناؤه لما أي واحد فيهم يتغيّر.
  static NumberFormat get _money {
    final String symbol = currencySymbol;
    if (_moneySymbol != symbol || _moneyShowSymbol != _showCurrencySymbol) {
      _moneySymbol = symbol;
      _moneyShowSymbol = _showCurrencySymbol;
      _moneyFormat = NumberFormat.currency(
        locale: 'en_US',
        symbol: amountPrefix,
        decimalDigits: 2,
      );
    }
    return _moneyFormat!;
  }

  static final NumberFormat _moneyPlain = NumberFormat('#,##0.00', 'en_US');

  /// `12,345.67 ج.م`
  static String money(double value) => _money.format(value);

  /// `12,345.67` (no currency symbol).
  static String moneyPlain(double value) => _moneyPlain.format(value);

  /// تكلفة الوحدة بأربع خانات عشرية (`10.0050`).
  ///
  /// المتوسط بيتخزن بـ4 خانات، وعرضه بخانتين كان بيخلي العملية الحسابية
  /// المرئية غلط: 26,981 × 10.01 = 269,961.09 المعروض، بينما الرقم الحقيقي
  /// 10.005 ضرب الكمية = 270,079.81. الرقم المعروض لازم يضرب صح.
  static final NumberFormat _unitCost = NumberFormat('#,##0.0000', 'en_US');

  /// `10.0050` — تكلفة الوحدة بدقة التخزين.
  static String unitCost(double value) => _unitCost.format(value);

  /// Balance as a human reads it: a credit balance (the customer is owed) is
  /// shown as `له 200.00`, a debit balance as a plain number. The signed value
  /// stays untouched in the data layer — this is display only.
  static String balanceText(double value) {
    if (value < -0.005) return 'له ${_moneyPlain.format(-value)}';
    return _moneyPlain.format(value);
  }

  /// Same as [balanceText] but with the currency symbol.
  static String balanceWithCurrency(double value) {
    if (value < -0.005) return 'له ${_money.format(-value)}';
    return _money.format(value);
  }

  /// Signed money, e.g. `+ 500.00 ج.م` / `− 500.00 ج.م`.
  ///
  /// Uses a real Unicode minus (U+2212) for better readability in Arabic
  /// contexts.
  static String signedMoney(double value) {
    if (value < 0) return '− ${_moneyPlain.format(-value)}$amountSuffix';
    if (value > 0) return '+ ${_moneyPlain.format(value)}$amountSuffix';
    return '0.00$amountSuffix';
  }

  // ---------------------------------------------------------------------------
  // Numbers
  // ---------------------------------------------------------------------------

  static final NumberFormat _integer = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _decimal = NumberFormat('#,##0.##', 'en_US');

  /// `12,345`
  static String integer(int value) => _integer.format(value);

  /// `12,345` or `12,345.5` — as many decimals as needed (max 2).
  static String number(num value) => _decimal.format(value);

  /// Quantities on receipts: `3` (int) or `2.5` (fractional), never with
  /// trailing zeros.
  static String quantity(double value) {
    if (value == value.roundToDouble()) {
      return _integer.format(value.toInt());
    }
    return _decimal.format(value);
  }

  /// Percentage: `12.5%`.
  static String percent(double value) {
    return '${_decimal.format(value)}%';
  }

  // ---------------------------------------------------------------------------
  // Dates & times
  // ---------------------------------------------------------------------------

  /// `2026/10/11  08:33 م`
  ///
  /// Uses 12-hour time with Arabic markers (`ص` / `م`), Latin digits, and
  /// the internationally unambiguous `yyyy/MM/dd` order.
  static String dateTime(DateTime value) {
    final DateTime l = value.toLocal();
    final int h24 = l.hour;
    final int h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final String ampm = h24 >= 12 ? 'م' : 'ص';
    return '${_datePart(l)}  ${_two(h12)}:${_two(l.minute)} $ampm';
  }

  /// `2026/10/11`
  static String date(DateTime value) => _datePart(value.toLocal());

  /// `08:33 م` — time only.
  static String time(DateTime value) {
    final DateTime l = value.toLocal();
    final int h24 = l.hour;
    final int h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final String ampm = h24 >= 12 ? 'م' : 'ص';
    return '${_two(h12)}:${_two(l.minute)} $ampm';
  }

  /// `11 أكتوبر 2026` — Arabic month name, Latin digits.
  ///
  /// Used where a "long" date is needed (statements, reports).
  static String longDate(DateTime value) {
    final DateTime l = value.toLocal();
    return '${l.day} ${_arabicMonth(l.month)} ${l.year}';
  }

  /// `أكتوبر 2026` — month + year, no day.
  ///
  /// Used by the salary page to display the month a payment covers, and
  /// anywhere a "period" label is required at month granularity.
  static String longMonth(DateTime value) {
    final DateTime l = value.toLocal();
    return '${_arabicMonth(l.month)} ${l.year}';
  }

  /// Short day label used in the receipts (`الأحد`).
  static String dayName(DateTime value) {
    final DateTime l = value.toLocal();
    return _arabicDays[(l.weekday - 1).clamp(0, 6)];
  }

  // ---------------------------------------------------------------------------
  // Relative time (`قبل 3 دقائق`)
  // ---------------------------------------------------------------------------

  static String relative(DateTime value) {
    final Duration diff = DateTime.now().difference(value);
    if (diff.inSeconds < 60) return 'قبل لحظات';
    if (diff.inMinutes < 60) return 'قبل ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'قبل ${diff.inHours} ساعة';
    if (diff.inDays < 7) return 'قبل ${diff.inDays} يوم';
    return dateTime(value);
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  static String _datePart(DateTime l) =>
      '${l.year.toString().padLeft(4, '0')}/'
      '${_two(l.month)}/${_two(l.day)}';

  static String _two(int n) => n.toString().padLeft(2, '0');

  static const List<String> _arabicDays = <String>[
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> _arabicMonths = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static String _arabicMonth(int month) =>
      _arabicMonths[(month - 1).clamp(0, 11)];
}
