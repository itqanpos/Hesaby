// lib/core/storage/storage_pressure.dart
//
// قد إيه التخزين المحلي اتلى. الشاشة بتقرا الحالة دي وبتنبّه الكاشير قبل
// ما المساحة تخلص، لأن امتلاء المساحة معناه إن بيعة أوفلاين مش هتتحفظ.

/// حالة المساحة المحلية.
enum StoragePressureLevel {
  /// في مساحة كافية.
  ok,

  /// قربت تمتلي — لازم تنبيه واضح للمستخدم.
  warning,

  /// امتلت — أي كتابة جديدة بترمي [LocalStorageFullException].
  full,
}

/// أرقام المخزن المحلي.
abstract final class StorageLimits {
  /// سقف مساحة الطابور والكاشات على الويب (16 ميجا).
  ///
  /// ليه سقف أصلاً ما دام IndexedDB بيسمح بأكتر؟ لأن المخزن كله بيتقرا في
  /// الذاكرة عند الإقلاع، وبيعادة كتابته مع كل بيعة. 16 ميجا = آلاف
  /// العمليات، وأي رقم أكبر من كده بيبطّأ الإقلاع على تليفون قديم من غير
  /// فايدة. المتصفح نفسه عنده سقف أكبر بكتير، فالرقم ده اختيارنا إحنا.
  static const int offlineLimitBytes = 16 * 1024 * 1024;

  /// نسبة التنبيه (75%).
  static const double warningRatio = 0.75;
}

/// لقطة من حالة المساحة: المستخدم، السقف، والتقييم.
class StoragePressure {
  const StoragePressure({
    required this.usedBytes,
    required this.limitBytes,
    required this.level,
  });

  /// مخزن بلا سقف معروف (SharedPreferences على الموبايل والديسكتوب).
  static const StoragePressure unlimited = StoragePressure(
    usedBytes: 0,
    limitBytes: 0,
    level: StoragePressureLevel.ok,
  );

  final int usedBytes;
  final int limitBytes;
  final StoragePressureLevel level;

  bool get isUnlimited => limitBytes <= 0;

  bool get isWarning => level == StoragePressureLevel.warning;

  bool get isFull => level == StoragePressureLevel.full;

  /// نسبة الاستخدام من ٠ لـ١ (صفر لو مفيش سقف).
  double get ratio => isUnlimited ? 0 : usedBytes / limitBytes;

  /// المساحة الفاضية بالبايت (صفر لو مفيش سقف).
  int get freeBytes {
    if (isUnlimited) return 0;
    final int free = limitBytes - usedBytes;
    return free < 0 ? 0 : free;
  }

  /// بيحسب التقييم من الأرقام.
  static StoragePressureLevel levelFor({
    required int usedBytes,
    required int limitBytes,
  }) {
    if (limitBytes <= 0) return StoragePressureLevel.ok;
    if (usedBytes >= limitBytes) return StoragePressureLevel.full;
    if (usedBytes >= limitBytes * StorageLimits.warningRatio) {
      return StoragePressureLevel.warning;
    }
    return StoragePressureLevel.ok;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is StoragePressure &&
        other.usedBytes == usedBytes &&
        other.limitBytes == limitBytes &&
        other.level == level;
  }

  @override
  int get hashCode => Object.hash(usedBytes, limitBytes, level);

  @override
  String toString() =>
      'StoragePressure(used: $usedBytes, limit: $limitBytes, '
      'level: ${level.name})';
}
