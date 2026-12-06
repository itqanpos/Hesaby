// lib/features/reports/data/repositories/reports_row_helpers.dart

// ============================================================================
// Row helpers
// ============================================================================

String reportAsString(Object? value) {
  if (value is String) return value;
  return value?.toString() ?? '';
}

double reportAsDouble(Object? value) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is num) return value.toDouble();
  if (value is String) {
    final double? parsed = double.tryParse(value);
    if (parsed != null) return parsed;
  }
  return 0;
}

String? reportAsNullableString(Object? value) {
  if (value == null) return null;
  if (value is String) {
    final String t = value.trim();
    return t.isEmpty ? null : t;
  }
  return value.toString();
}

DateTime reportAsDate(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is String) {
    final DateTime? parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toUtc();
  }
  return DateTime.now().toUtc();
}

String reportShortCashierId(String id) {
  if (id.length <= 6) return id;
  return 'كاشير ${id.substring(id.length - 6)}';
}
