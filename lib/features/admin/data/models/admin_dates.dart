// lib/features/admin/data/models/admin_dates.dart

/// Postgres timestamps reach the app as ISO strings, sometimes with a space
/// separator or a bare `+00` suffix that [DateTime.tryParse] rejects.
///
/// Returns null when the value is missing or unreadable, so a broken date
/// prints as blank instead of silently becoming "now". Callers that need a
/// value (an ordering key, say) decide their own fallback.
DateTime? parseAdminDate(Object? value) {
  if (value is DateTime) return value.toLocal();
  if (value is! String) return null;
  DateTime? parsed = DateTime.tryParse(value);
  if (parsed == null) {
    String normalized = value.trim();
    if (normalized.contains(' ')) {
      normalized = normalized.replaceFirst(' ', 'T');
    }
    if (normalized.endsWith('+00')) {
      normalized = normalized.replaceAll('+00', 'Z');
    }
    parsed = DateTime.tryParse(normalized);
  }
  return parsed?.toLocal();
}
