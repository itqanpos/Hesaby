// lib/features/pos/domain/pos_available_label.dart

/// المتاح بشكل مفهوم للكاشير، بوحدة السطر اللي قدامه.
///
/// [available] محفوظ بالوحدة الأساسية (قطعة)، والسطر ممكن يكون بالكرتونة
/// (معامل 12). رقم خام زي «30» على سطر بالكرتونة بيقرأ كأنه 30 كرتونة،
/// فبنقول الاتنين: «2 كرتونة و6 (30 من الوحدة الأساسية)».
String availableLabel({
  required double available,
  required double conversionFactor,
  required String unitName,
}) {
  final String base = _qty(available);
  if (conversionFactor <= 1) return base;

  final double inUnits = available / conversionFactor;
  final int whole = inUnits.floor();
  final double rest = available - whole * conversionFactor;

  if (whole == 0) {
    return 'أقل من $unitName واحدة ($base من الوحدة الأساسية)';
  }
  if (rest.abs() < 0.0001) {
    return '$whole $unitName ($base من الوحدة الأساسية)';
  }
  return '$whole $unitName و${_qty(rest)} ($base من الوحدة الأساسية)';
}

String _qty(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(2);
}
