// lib/shared/utils/server_error_message.dart

/// رسالة السيرفر الحقيقية لما تكون عربية ومفهومة للمستخدم.
///
/// الباك-إند بيرجّع رسايل عربية واضحة (حدود الباقة، رسايل التريجرز،
/// قيود البيانات…)، والتطبيق كان بيحوّل أي خطأ مش معروف لنص عام زي
/// «حدث خطأ غير متوقع»، فالسبب الحقيقي كان بيضيع ومحدش يعرف يعمل إيه.
/// الدالة دي بتستخرج الرسالة من [PostgrestException] أو من نص أي استثناء
/// تانية، وبترجّع `null` لو مفيش رسالة عربية مفهومة — وقتها الشاشة تعرض
/// نصها العام زي ما هي.
library;

/// بترجّع الرسالة العربية اللي المفروض تتعرض، أو `null`.
String? serverMessageOf(Object? error) {
  if (error == null) return null;
  final String raw = rawErrorText(error);
  if (raw.trim().isEmpty) return null;

  for (final String candidate in _messageCandidates(raw)) {
    final String clean = _clean(candidate);
    if (_looksUserFacing(clean)) return clean;
  }

  // بعض الاستثناءات بتحمل الرسالة العربية كنص كامل من غير أي غلاف.
  final String whole = _clean(raw);
  if (_looksUserFacing(whole)) return whole;
  return null;
}

/// هل الخطأ سببه حد الباقة (عدد مندوبين/فروع/فواتير…)؟
bool isPlanLimitError(Object? error) {
  if (error == null) return false;
  final String raw = rawErrorText(error);
  return raw.contains('PLAN_LIMIT') ||
      raw.contains('kind=reps') ||
      raw.contains('kind=branches') ||
      raw.contains('باقة');
}

/// نص الخطأ الخام بكل تفاصيله (رسالة + تفاصيل + تلميح + كود).
String rawErrorText(Object? error) {
  if (error == null) return '';
  if (error is Map) {
    return <String>[
      error['message']?.toString() ?? '',
      error['details']?.toString() ?? '',
      error['hint']?.toString() ?? '',
      error['code']?.toString() ?? '',
    ].join(' | ');
  }
  return error.toString();
}

/// بيجيب كل النصوص المرشّحة تبقى رسالة، من JSON أو من صيغة
/// `PostgrestException(message: …, code: …, details: …, hint: …)`.
Iterable<String> _messageCandidates(String raw) sync* {
  final RegExp json = RegExp(r'"message"\s*:\s*"((?:[^"\\]|\\.)*)"');
  for (final RegExpMatch m in json.allMatches(raw)) {
    yield _unescape(m.group(1) ?? '');
  }
  final RegExp plain =
      RegExp(r'message:\s*(.+?)(?=,\s*(?:code|details|hint):|,\s*$|\)\s*$)');
  for (final RegExpMatch m in plain.allMatches(raw)) {
    yield m.group(1) ?? '';
  }
  // صيغة `details: usage=3 limit=3 kind=reps` مش رسالة، بنتجاهلها.
}

String _unescape(String value) => value
    .replaceAll(r'\n', ' ')
    .replaceAll(r'\"', '"')
    .replaceAll(r'\\', r'\');

String _clean(String value) => value
    .replaceAll(RegExp(r'^[\s"«»]+'), '')
    .replaceAll(RegExp(r'[\s"«»]+$'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// رسالة تصلح للعرض: عربية، بطول معقول، ومش نص تقني.
bool _looksUserFacing(String value) {
  if (value.length < 8 || value.length > 400) return false;
  if (!RegExp(r'[\u0600-\u06FF]').hasMatch(value)) return false;
  const List<String> technical = <String>[
    'Exception',
    'Stack',
    'null value in column',
    'violates',
    'duplicate key value',
    'SQLSTATE',
    'Postgrest',
    'http',
    'Error:',
  ];
  for (final String t in technical) {
    if (value.contains(t)) return false;
  }
  return true;
}
