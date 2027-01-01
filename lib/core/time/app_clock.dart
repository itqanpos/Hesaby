// lib/core/time/app_clock.dart

import 'package:flutter/foundation.dart';

/// مصدر الوقت الوحيد للتطبيق.
///
/// الفترات الافتراضية في التقارير والكشوف بتتحسب من «النهارده» — ولما
/// الشاشات بتستخدم `DateTime.now()` مباشرة، الـgolden بيتغيّر لما السنة
/// تتغيّر (ده اللي حصل أول يناير: ٢٠٢٦ بقت ٢٠٢٧ وثلاث لقطات فشلت).
/// الاختبار بيثبّت الساعة من هنا بدل ما يتغطى على التاريخ في كل شاشة.
abstract final class AppClock {
  static DateTime Function() _now = DateTime.now;

  /// الوقت الحالي. الشاشات بتقراه من هنا مش من `DateTime.now()`.
  static DateTime now() => _now();

  /// يثبّت الساعة على لحظة معيّنة — للاختبارات فقط.
  @visibleForTesting
  static void freeze(DateTime fixed) => _now = () => fixed;

  /// يرجّع الساعة الطبيعية — للاختبارات فقط.
  @visibleForTesting
  static void reset() => _now = DateTime.now;
}
