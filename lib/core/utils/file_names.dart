/// File names that survive a printer driver, a browser download and every
/// filesystem: latin letters, digits, dash and underscore only.
///
/// Arabic names stay on the paper. A file name carries the identity a person
/// can search for later — an invoice number, a date — never a translated name
/// or a raw epoch/hash.
abstract final class FileNames {
  /// Latin-safe fragment: non-latin runs become a single dash.
  static String part(String? value, {String fallback = 'doc'}) {
    final String cleaned = (value ?? '')
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return cleaned.isEmpty ? fallback : cleaned;
  }

  /// `2026-12-12`
  static String date(DateTime value) {
    final DateTime l = value.toLocal();
    final String y = l.year.toString().padLeft(4, '0');
    final String m = l.month.toString().padLeft(2, '0');
    final String d = l.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// `2026-12-12-0930`
  static String dateTime(DateTime value) {
    final DateTime l = value.toLocal();
    final String h = l.hour.toString().padLeft(2, '0');
    final String mi = l.minute.toString().padLeft(2, '0');
    return '${date(l)}-$h$mi';
  }
}
