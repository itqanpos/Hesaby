// tool/design_token_gate.dart
//
// بوابة التصميم: بتمنع لون أو مقاس صريح (hard-coded) في الكود.
//
// ليه؟ لأن الشاشات بتتفزلك بالألوان والمقاسات المكتوبة بالإيد، فكل شاشة
// بتطلع بشكل مختلف عن التانية. التوكنز موجودة في `app_colors.dart` والثيم،
// والقاعدة الجديدة: الجديد كله من التوكنز.
//
// إزاي بيمنع من غير ما يوقف الفريق من أول يوم؟ فيه baseline
// (`tool/design_token_baseline.json`) فيه عدد المخالفات الموجود **دلوقتي**
// لكل ملف. القاعدة:
//   • ملف مش في الـbaseline ومعاه أي مخالفة  → فشل (صفر تسامح للجديد)
//   • ملف في الـbaseline وزاد عدده           → فشل (مايزيدش)
//   • ملف في الـbaseline وقل عدده            → يعدّي، والـbaseline بيتحدّث
//                                              بأمر `--update`
//
// التشغيل:  dart run tool/design_token_gate.dart
// التحديث:  dart run tool/design_token_gate.dart --update
//
// مفيش dependencies: dart:io و dart:convert بس.

import 'dart:convert';
import 'dart:io';

const String _baselinePath = 'tool/design_token_baseline.json';

/// الأنماط الممنوعة. كل نمط ليه اسم ثابت بيظهر في الرسالة والـbaseline.
final Map<String, RegExp> _rules = <String, RegExp>{
  // لون صريح: Color(0xFF...) أو Colors.red
  // لون صريح: Color(0xFF...) أو Colors.red — من غير ما يلمس AppColors.*
  // (التوكنز نفسها هي الحل، مش المخالفة).
  'color': RegExp(r'Color\(0x|(?<![A-Za-z_])Colors\.[a-zA-Z]'),
  // مقاس خط صريح: fontSize: 14
  'fontSize': RegExp(r'fontSize:\s*[0-9]'),
  // مسافات صريحة: EdgeInsets.all(12) / EdgeInsets.symmetric(horizontal: 8)
  // رقم صريح جوه EdgeInsets — من غير ما يلمس أسماء توكنز فيها أرقام
  // (AppSpacing.s16 مش مخالفة).
  'spacing': RegExp(r'EdgeInsets\.\w+\([^)]*\b[0-9]'),
  // أبعاد صريحة: SizedBox(width: 16) / SizedBox(height: 48)
  'size': RegExp(r'SizedBox\(\s*(?:width|height):\s*[0-9]'),
};

/// الملفات المستثناة: كود مولّد، وملفات التوكنز نفسها (هي مصدر اللون).
bool _isExcluded(String path) {
  if (path.endsWith('.g.dart') || path.endsWith('.freezed.dart')) return true;
  if (path.contains('/l10n/')) return true;
  if (path.endsWith('app_colors.dart')) return true;
  if (path.endsWith('app_theme.dart')) return true;
  return false;
}

Map<String, Map<String, int>> _scan() {
  final Directory lib = Directory('lib');
  if (!lib.existsSync()) {
    stderr.writeln('مفيش مجلد lib — شغّل الأمر من جذر المشروع.');
    exit(2);
  }

  final Map<String, Map<String, int>> found = <String, Map<String, int>>{};
  final List<File> files = lib
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  for (final File file in files) {
    final String path = file.path.replaceAll('\\', '/');
    if (_isExcluded(path)) continue;
    final List<String> lines = file.readAsLinesSync();
    final Map<String, int> counts = <String, int>{};
    for (final String line in lines) {
      for (final MapEntry<String, RegExp> rule in _rules.entries) {
        if (rule.value.hasMatch(line)) {
          counts[rule.key] = (counts[rule.key] ?? 0) + 1;
        }
      }
    }
    if (counts.isNotEmpty) {
      found[path] = counts;
    }
  }
  return found;
}

Map<String, dynamic> _loadBaseline() {
  final File file = File(_baselinePath);
  if (!file.existsSync()) {
    return <String, dynamic>{'files': <String, dynamic>{}};
  }
  final Object? decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map<String, dynamic>) {
    stderr.writeln('الـbaseline مش JSON صالح.');
    exit(2);
  }
  return decoded;
}

void _writeBaseline(Map<String, Map<String, int>> found) {
  final Map<String, Map<String, int>> sorted = Map<String, Map<String, int>>.fromEntries(
    found.entries.toList()..sort((MapEntry<String, Map<String, int>> a, MapEntry<String, Map<String, int>> b) => a.key.compareTo(b.key)),
  );
  final String body = const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
    '//': 'Baseline لبوابة التصميم. الأمر --update بيعيد توليده. '
        'الملفات اللي مش هنا = صفر تسامح.',
    'files': sorted,
  });
  File(_baselinePath).writeAsStringSync('$body\n');
}

/// تست داخلي للقاعدة نفسها: `AppColors.x` توكنز مش مخالفة، و`Colors.red`
/// مخالفة. بيتشغّل مع كل تشغيل عشان القاعدة ما تنكسرش تاني بصمت.
void _assertRule() {
  final RegExp color = _rules['color']!;
  void expectMatch(String line, bool shouldMatch) {
    if (color.hasMatch(line) != shouldMatch) {
      stderr.writeln('قاعدة اللون غلط على: $line');
      exit(2);
    }
  }

  expectMatch('const c = AppColors.ink;', false);
  expectMatch('const c = DeskColors.border;', false);
  expectMatch('const c = PdfColors.meta;', false);
  expectMatch('const c = Colors.red;', true);
  expectMatch('const c = Color(0xFF123456);', true);

  final RegExp spacing = _rules['spacing']!;
  void expectSpacing(String line, bool shouldMatch) {
    if (spacing.hasMatch(line) != shouldMatch) {
      stderr.writeln('قاعدة المسافات غلط على: $line');
      exit(2);
    }
  }

  expectSpacing('padding: const EdgeInsets.all(AppSpacing.s12),', false);
  expectSpacing('padding: const EdgeInsets.only(top: AppSpacing.s8),', false);
  expectSpacing('padding: const EdgeInsets.all(12),', true);
  expectSpacing('padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),', true);
}

void main(List<String> args) {
  _assertRule();
  final bool update = args.contains('--update');
  final Map<String, Map<String, int>> found = _scan();

  if (update) {
    _writeBaseline(found);
    final int total = found.values.fold<int>(
      0,
      (int sum, Map<String, int> c) => sum + c.values.fold<int>(0, (int s, int v) => s + v),
    );
    stdout.writeln('اتحدّث الـbaseline: ${found.length} ملف، $total مخالفة قديمة.');
    return;
  }

  final Map<String, dynamic> baseline = _loadBaseline();
  final Map<String, dynamic> known =
      (baseline['files'] as Map<String, dynamic>?) ?? <String, dynamic>{};

  final List<String> failures = <String>[];
  int newFiles = 0;
  int grown = 0;

  for (final MapEntry<String, Map<String, int>> entry in found.entries) {
    final Map<String, dynamic>? allowed = known[entry.key] as Map<String, dynamic>?;
    for (final MapEntry<String, int> rule in entry.value.entries) {
      final int max = (allowed?[rule.key] as int?) ?? 0;
      if (rule.value > max) {
        if (allowed == null) {
          newFiles++;
          failures.add('${entry.key}: ${rule.key} ×${rule.value} — ملف مش في الـbaseline (صفر تسامح).');
        } else {
          grown++;
          failures.add('${entry.key}: ${rule.key} زاد من $max لـ${rule.value}.');
        }
      }
    }
  }

  if (failures.isEmpty) {
    final int cleaned = known.keys.where((String k) => !found.containsKey(k)).length;
    stdout.writeln('بوابة التصميم: تمام — مفيش لون/مقاس صريح جديد.');
    if (cleaned > 0) {
      stdout.writeln('فيه $cleaned ملف اتظبط خالص — شغّل --update عشان الـbaseline ينزل.');
    }
    return;
  }

  stdout.writeln('بوابة التصميم: ${failures.length} مخالفة جديدة'
      ' ($newFiles ملف جديد، $grown ملف زاد).');
  stdout.writeln('');
  for (final String line in failures.take(40)) {
    stdout.writeln('  • $line');
  }
  if (failures.length > 40) {
    stdout.writeln('  … و${failures.length - 40} كمان.');
  }
  stdout.writeln('');
  stdout.writeln('البديل: استخدم توكنز app_colors.dart / app_theme.dart، '
      'أو TextTheme، أو الثوابت الموجودة في الشاشة.');
  exit(1);
}
