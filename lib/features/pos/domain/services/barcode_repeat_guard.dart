// lib/features/pos/domain/services/barcode_repeat_guard.dart

/// حارس تكرار قراءة الباركود.
///
/// الكاميرا بترصد نفس الباركود في كذا فريم ورا بعض (الفريمات بتيجي كل ~50ms
/// والصنف لسه قصاد الكاميرا)، فمن غير حارس الصنف بيتضاف للسلة مرتين في
/// نص ثانية. الحارس بيعدّي القيمة مرة واحدة، وبعدين بيرفض نفس القيمة
/// لحد ما نافذة [window] تخلص — يعني تقدر تمسح نفس الصنف تاني بعد ثانية
/// ونص لو الكاشير رجّعه للكاميرا عن قصد.
class BarcodeRepeatGuard {
  BarcodeRepeatGuard({this.window = const Duration(milliseconds: 1500)});

  /// المدة اللي نفس الباركود بيتجاه فيها بعد أول قراءة.
  final Duration window;

  String? _last;
  DateTime? _lastAt;

  /// `true` لو القيمة تستاه تتعالج دلوقتي.
  ///
  /// القيمة الفاضية بترجع `false` على طول، والقيمة المقبولة بتتسجل كآخر
  /// قيمة عشان القراءات اللي بعدها في نفس النافذة تتجاهل.
  bool shouldAccept(String value, {DateTime? now}) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty) return false;

    final DateTime at = now ?? DateTime.now();
    final String? last = _last;
    final DateTime? lastAt = _lastAt;
    if (last == trimmed && lastAt != null && at.difference(lastAt) < window) {
      return false;
    }

    _last = trimmed;
    _lastAt = at;
    return true;
  }

  /// بينسى آخر قيمة — لما الكاميرا تقفل وتفتح من جديد.
  void reset() {
    _last = null;
    _lastAt = null;
  }
}
