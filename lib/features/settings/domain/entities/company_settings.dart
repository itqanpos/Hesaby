// lib/features/settings/domain/entities/company_settings.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// Font weight used in printed documents (thermal + A4).
enum PrintFontWeight {
  normal,
  medium,
  bold;

  static PrintFontWeight fromString(String? value) {
    switch (value) {
      case 'medium':
        return PrintFontWeight.medium;
      case 'bold':
        return PrintFontWeight.bold;
      default:
        return PrintFontWeight.normal;
    }
  }

  String get value => name;

  String get label => switch (this) {
        PrintFontWeight.normal => 'عادي',
        PrintFontWeight.medium => 'متوسط',
        PrintFontWeight.bold => 'عريض',
      };
}

/// Per-company business defaults + print preferences.
@immutable
class CompanySettings extends Equatable {
  const CompanySettings({
    required this.companyId,
    required this.defaultTaxRate,
    required this.maxDiscountPercent,
    required this.allowSaleWithoutStock,
    required this.allowCreditSale,
    required this.receiptFooter,
    this.requireShiftClose = false,
    this.shiftAutoOpen = false,
    this.shiftAutoClose = false,
    this.workStartTime = '09:00',
    this.restWeekday,
    required this.printFontScale,
    required this.printFontWeight,
    required this.printFontScaleA4,
    required this.printDirectEnabled,
    required this.showTaxNumberOnPrint,
    required this.showCommercialRegisterOnPrint,
    required this.showCurrencySymbol,
    required this.showQrOnPrint,
    required this.createdAt,
    required this.updatedAt,
    this.logoUrl,
  });

  factory CompanySettings.defaults(String companyId) => CompanySettings(
        companyId: companyId,
        defaultTaxRate: 0,
        maxDiscountPercent: 100,
        allowSaleWithoutStock: false,
        allowCreditSale: true,
        requireShiftClose: false,
        shiftAutoOpen: false,
        shiftAutoClose: false,
        workStartTime: '09:00',
        receiptFooter: 'شكرًا لتعاملكم معنا',
        printFontScale: 1.0,
        printFontWeight: PrintFontWeight.normal,
        printFontScaleA4: 1.0,
        printDirectEnabled: false,
        showTaxNumberOnPrint: false,
        showCommercialRegisterOnPrint: false,
        showCurrencySymbol: true,
        showQrOnPrint: false,
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

  final String companyId;

  final double defaultTaxRate;
  final double maxDiscountPercent;
  final bool allowSaleWithoutStock;
  final bool allowCreditSale;

  /// «إلزام إغلاق الوردية» (`company_settings.require_shift_close`).
  ///
  /// مقفول (الافتراضي): البيع مش بيتوقف على وردية — لو مفيش وردية بتتفتح
  /// تلقائيًا مع أول حركة كاش، ولو فيه وردية من يوم سابق الحركة بتتربط بيها
  /// والشاشة بتنبه تقفلها.
  /// مشغّل: سلوك ما قبل 19 ديسمبر — أي حركة كاش محتاجة وردية مفتوحة النهاردة.
  final bool requireShiftClose;

  /// «فتح الوردية تلقائيًا كل يوم» (`company_settings.shift_auto_open`).
  ///
  /// مشغّل: أول ما المستخدم يفتح التطبيق في يوم جديد بتتفتح له وردية
  /// بالرصيد الموجود في الدرج (المتوقع في آخر وردية مقفولة) — من غير زرار
  /// ومن غير كتابة رصيد. مقفول: الوردية بتتفتح بإيد زي ما هي.
  final bool shiftAutoOpen;

  /// «قفل الوردية إجباري» (`company_settings.shift_auto_close`).
  ///
  /// مشغّل: أي وردية من يوم سابق بتتقفل قبل اليوم الجديد (12 بالليل)،
  /// والمعدود بيفضل فاضي والفرق بيفضل مفتوح في التقرير لحد ما حد يسجّله.
  final bool shiftAutoClose;

  /// ساعة بداية العمل بصيغة `HH:mm` (`company_settings.work_start_time`).
  /// منها بيتحسب التأخير — **تقرير بس، مفيش خصم**.
  final String workStartTime;

  /// دقايق بداية العمل من أول اليوم، أو `null` لو النص مش صالح.
  int? get workStartMinutes {
    final List<String> parts = workStartTime.split(':');
    if (parts.length < 2) return null;
    final int? hour = int.tryParse(parts[0]);
    final int? minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  final String receiptFooter;

  final String? logoUrl;
  final double printFontScale;
  final PrintFontWeight printFontWeight;
  final double printFontScaleA4;
  final bool printDirectEnabled;

  /// Whether the company tax number is printed on receipts/invoices.
  final bool showTaxNumberOnPrint;

  /// Whether the company commercial register is printed on
  /// receipts/invoices.
  final bool showCommercialRegisterOnPrint;

  /// Whether the currency symbol (ج.م) is printed next to amounts.
  final bool showCurrencySymbol;

  /// هل يطبع QR أسفل الإيصالات؟ (`company_settings.show_qr_on_print`)
  final bool showQrOnPrint;

  /// يوم الراحة الأسبوعي: 1 = الاثنين … 7 = الأحد (نفس ترقيم
  /// `DateTime.weekday`). `null` = مفيش يوم راحة (الافتراضي).
  final int? restWeekday;

  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasTax => defaultTaxRate > 0;
  bool get allowsDiscount => maxDiscountPercent > 0;
  bool get hasLogo => logoUrl != null && logoUrl!.trim().isNotEmpty;

  @override
  List<Object?> get props => <Object?>[
        companyId,
        defaultTaxRate,
        maxDiscountPercent,
        allowSaleWithoutStock,
        allowCreditSale,
        requireShiftClose,
        shiftAutoOpen,
        shiftAutoClose,
        workStartTime,
        restWeekday,
        receiptFooter,
        logoUrl,
        printFontScale,
        printFontWeight,
        printFontScaleA4,
        printDirectEnabled,
        showTaxNumberOnPrint,
        showCommercialRegisterOnPrint,
        showCurrencySymbol,
        showQrOnPrint,
        createdAt,
        updatedAt,
      ];

  CompanySettings copyWith({
    double? defaultTaxRate,
    double? maxDiscountPercent,
    bool? allowSaleWithoutStock,
    bool? allowCreditSale,
    bool? requireShiftClose,
    bool? shiftAutoOpen,
    bool? shiftAutoClose,
    String? workStartTime,
    int? restWeekday,
    bool clearRestWeekday = false,
    String? receiptFooter,
    String? logoUrl,
    bool clearLogo = false,
    double? printFontScale,
    PrintFontWeight? printFontWeight,
    double? printFontScaleA4,
    bool? printDirectEnabled,
    bool? showTaxNumberOnPrint,
    bool? showCommercialRegisterOnPrint,
    bool? showCurrencySymbol,
    bool? showQrOnPrint,
    DateTime? updatedAt,
  }) {
    return CompanySettings(
      companyId: companyId,
      defaultTaxRate: defaultTaxRate ?? this.defaultTaxRate,
      maxDiscountPercent: maxDiscountPercent ?? this.maxDiscountPercent,
      allowSaleWithoutStock:
          allowSaleWithoutStock ?? this.allowSaleWithoutStock,
      allowCreditSale: allowCreditSale ?? this.allowCreditSale,
      requireShiftClose: requireShiftClose ?? this.requireShiftClose,
      shiftAutoOpen: shiftAutoOpen ?? this.shiftAutoOpen,
      shiftAutoClose: shiftAutoClose ?? this.shiftAutoClose,
      workStartTime: workStartTime ?? this.workStartTime,
      restWeekday: clearRestWeekday ? null : (restWeekday ?? this.restWeekday),
      receiptFooter: receiptFooter ?? this.receiptFooter,
      logoUrl: clearLogo ? null : (logoUrl ?? this.logoUrl),
      printFontScale: printFontScale ?? this.printFontScale,
      printFontWeight: printFontWeight ?? this.printFontWeight,
      printFontScaleA4: printFontScaleA4 ?? this.printFontScaleA4,
      printDirectEnabled: printDirectEnabled ?? this.printDirectEnabled,
      showTaxNumberOnPrint:
          showTaxNumberOnPrint ?? this.showTaxNumberOnPrint,
      showCommercialRegisterOnPrint: showCommercialRegisterOnPrint ??
          this.showCommercialRegisterOnPrint,
      showCurrencySymbol: showCurrencySymbol ?? this.showCurrencySymbol,
      showQrOnPrint: showQrOnPrint ?? this.showQrOnPrint,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() =>
      'CompanySettings(companyId: $companyId, '
      'tax: $defaultTaxRate, '
      'maxDiscount: $maxDiscountPercent, '
      'hasLogo: $hasLogo, '
      'showTaxNumberOnPrint: $showTaxNumberOnPrint, '
      'showCommercialRegisterOnPrint: $showCommercialRegisterOnPrint, '
      'showCurrencySymbol: $showCurrencySymbol, showQrOnPrint: $showQrOnPrint, '
      'requireShiftClose: $requireShiftClose)';
}

/// أيام الأسبوع بترقيم `DateTime.weekday` (1 = الاثنين … 7 = الأحد).
const Map<int, String> kWeekdayNames = <int, String>{
  1: 'الاثنين',
  2: 'الثلاثاء',
  3: 'الأربعاء',
  4: 'الخميس',
  5: 'الجمعة',
  6: 'السبت',
  7: 'الأحد',
};

/// هل [date] هو يوم الراحة الأسبوعي للشركة؟
///
/// [restWeekday] بترقيم `DateTime.weekday`؛ `null` معناه مفيش يوم راحة.
bool isRestWeekday(DateTime date, int? restWeekday) =>
    restWeekday != null && date.weekday == restWeekday;
