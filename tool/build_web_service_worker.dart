// tool/build_web_service_worker.dart
//
// بيولّد service worker الإنتاج اللي بيخلي التطبيق يفتح والشبكة مقطوعة.
//
// ليه مابنستخدمش `--pwa-strategy=offline-first` بتاع Flutter؟ لأن الوركفلو
// بيعيد تسمية الباندل بعد البناء (`main.<hash>.dart.js`)، والـSW اللي
// Flutter بيولّده بيتكتب **قبل** كده وبيفضل بيطلب `main.dart.js` — يعني
// الـprecache بيفشل والـSW مابيتثبّتش أصلاً. هنا التوليد بيحصل في آخر خطوة،
// بعد التسمية، فالأسماء اللي بيدخلها الكاش هي الأسماء النهائية.
//
// التشغيل:
//   dart run tool/build_web_service_worker.dart \
//     --build-dir build/web \
//     --template tool/web_sw/service_worker_template.js \
//     --label "$GITHUB_SHA" \
//     --require-canvaskit
//
// كل المسارات الاختيارية ليها قيمة افتراضية مطابقة للوركفلو.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// مكان مخرج البناء الافتراضي.
const String defaultBuildDir = 'build/web';

/// قالب الـservice worker (مصدر الحقيقة، مش الملف المولّد).
const String defaultTemplatePath = 'tool/web_sw/service_worker_template.js';

/// اسم الملف اللي التطبيق بيسجّله فعلاً.
///
/// `push_service.dart` بيسجّل `firebase-messaging-sw.js` (المسار مبني على
/// `<base href>`)، وبعد التوليد الملف ده **هو** الـSW بتاعنا: بيعمل الـshell
/// أوفلاين وبيحمّل هاندلر البوش جواه. سبب اختيار الاسم ده مش عشوائي:
/// المتصفح بيسمح بتسجيل واحد لكل نطاق، فلو الـshell اتسجّل باسم تاني كان
/// هيشيل تسجيل البوش والعكس.
const String defaultOutputName = 'firebase-messaging-sw.js';

/// أسماء إضافية بنكتب فيها نفس الملف.
///
/// المتصفح اللي عليه تسجيل قديم على `flutter_service_worker.js` بيسأل عن
/// الملف ده عند فحص التحديث؛ لما يلاقي فيه الـSW الجديد بيدخل مكان القديم
/// من غير ما يحتاج صفحة تفتح.
const List<String> extraOutputNames = <String>['flutter_service_worker.js'];

/// ملفات مابنحطهاش في الكاش.
const Set<String> excludedFileNames = <String>{
  // ملفات إعدادات الاستضافة، مش جزء من التطبيق.
  '_headers',
  '_redirects',
  '404.html',
  // نسخة التطبيق: لو اتكاشت، شاشة «فيه تحديث» هتفضل تقرا نسخة قديمة.
  'version.json',
  // ملفات الـservice worker نفسها.
  'service_worker.js',
  'sw.js',
  'firebase-messaging-sw.js',
  'flutter_service_worker.js',
  'push-worker.js',
  // صفحات قانونية مالهاش لازمة أوفلاين.
  'privacy.html',
  'terms.html',
};

/// مسارات مابنحطهاش في الكاش.
const List<String> excludedPathPrefixes = <String>[
  // canvaskit بيتحمّل من `/ck/<engine>/` (البوتستراب بيحدد المسار ده)،
  // والنسخة القديمة دي نفس الملفات — تحطيط الاتنين معناه ٥ ميجا زيادة في
  // الكاش من غير أي فايدة.
  'canvaskit/',
];

/// ملف واحد في مخرج البناء.
class WebAsset {
  const WebAsset({
    required this.path,
    required this.bytes,
    required this.sha256,
  });

  /// المسار بالنسبة لجذر الموقع (مثال: `assets/assets/fonts/Cairo.ttf`).
  final String path;
  final int bytes;

  /// بصمة SHA-256 بالست عشري.
  final String sha256;
}

/// نتيجة التوليد.
class ServiceWorkerBuild {
  const ServiceWorkerBuild({
    required this.version,
    required this.assets,
    required this.output,
    required this.label,
  });

  /// نسخة الكاش: بصمة محتوى الملفات اللي في الكاش.
  final String version;
  final List<WebAsset> assets;
  final String output;
  final String label;

  int get totalBytes =>
      assets.fold<int>(0, (int total, WebAsset asset) => total + asset.bytes);

  List<String> get urls =>
      assets.map((WebAsset asset) => asset.path).toList(growable: false);
}

/// هل الملف ده بيدخل الكاش؟
bool isPrecached(String path) {
  final String name = path.split('/').last;
  if (excludedFileNames.contains(name)) return false;
  for (final String prefix in excludedPathPrefixes) {
    if (path.startsWith(prefix)) return false;
  }
  // خرائط المصدر مالهاش لازمة وقت التشغيل.
  if (path.endsWith('.map')) return false;
  return true;
}

/// بيبني محتوى الـservice worker من القالب وقائمة الملفات.
///
/// بيرمي [StateError] برسالة واضحة لو المخرج مش مخرج نشر سليم (باندل ناقص،
/// أو canvaskit مش موجود والفحص مطلوب) — أحسن من نشر SW بيكاش نصف التطبيق.
ServiceWorkerBuild renderServiceWorker({
  required String template,
  required List<WebAsset> assets,
  String label = '',
  bool requireCanvaskit = false,
}) {
  if (!template.contains('__SW_VERSION__') ||
      !template.contains('__SW_PRECACHE__')) {
    throw StateError(
      'The service worker template has no __SW_VERSION__/__SW_PRECACHE__ '
      'placeholder. Pass --template pointing at '
      'tool/web_sw/service_worker_template.js.',
    );
  }

  final List<WebAsset> included = assets
      .where((WebAsset asset) => isPrecached(asset.path))
      .toList(growable: false)
    ..sort((WebAsset a, WebAsset b) => a.path.compareTo(b.path));

  _validateLayout(included, requireCanvaskit: requireCanvaskit);

  final StringBuffer digest = StringBuffer();
  for (final WebAsset asset in included) {
    digest.writeln('${asset.path}:${asset.sha256}');
  }
  final String version = sha256
      .convert(utf8.encode(digest.toString()))
      .toString()
      .substring(0, 12);

  final String output = template
      .replaceAll('__SW_VERSION__', version)
      .replaceAll('__SW_LABEL__', _sanitizeLabel(label))
      .replaceAll(
        '__SW_PRECACHE__',
        jsonEncode(
          included.map((WebAsset asset) => asset.path).toList(growable: false),
        ),
      );

  final String? leftover = RegExp(r'__SW_[A-Z_]+__').stringMatch(output);
  if (leftover != null) {
    throw StateError('The generated service worker still has $leftover.');
  }

  return ServiceWorkerBuild(
    version: version,
    assets: included,
    output: output,
    label: _sanitizeLabel(label),
  );
}

/// بيقرا ملفات مخرج البناء ويحسب بصمة كل واحد.
List<WebAsset> readBuildAssets(Directory buildDir) {
  if (!buildDir.existsSync()) {
    throw StateError('Build directory not found: ${buildDir.path}');
  }

  final String root = buildDir.path.replaceAll('\\', '/');
  final List<WebAsset> assets = <WebAsset>[];
  for (final FileSystemEntity entity
      in buildDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final String full = entity.path.replaceAll('\\', '/');
    final String relative =
        full.substring(root.length).replaceFirst(RegExp('^/+'), '');
    final List<int> bytes = entity.readAsBytesSync();
    assets.add(
      WebAsset(
        path: relative,
        bytes: bytes.length,
        sha256: sha256.convert(bytes).toString(),
      ),
    );
  }
  return assets;
}

void _validateLayout(List<WebAsset> included, {required bool requireCanvaskit}) {
  final Set<String> paths =
      included.map((WebAsset asset) => asset.path).toSet();

  final List<String> missing = <String>[];
  if (!paths.contains('index.html')) missing.add('index.html');
  if (!paths.contains('flutter_bootstrap.js')) missing.add('flutter_bootstrap.js');

  final bool hasBundle = included.any(
    (WebAsset asset) => RegExp(r'^main(\.[0-9a-f]+)?\.dart\.js$').hasMatch(
      asset.path,
    ),
  );
  if (!hasBundle) missing.add('main.<hash>.dart.js');

  if (requireCanvaskit) {
    final bool hasCanvasKit = included.any(
      (WebAsset asset) =>
          RegExp(r'^ck/[^/]+/chromium/canvaskit\.wasm$').hasMatch(asset.path),
    );
    if (!hasCanvasKit) missing.add('ck/<engine>/chromium/canvaskit.wasm');
  }

  if (missing.isNotEmpty) {
    throw StateError(
      'The build output is not a deployable web build; missing: '
      '${missing.join(', ')}. The offline shell would not open.',
    );
  }
}

/// علامة التشغيل بتتكتب جوه الملف للتشخيص بس، فمابنسمحش بأي حاجة غير آمنة.
String _sanitizeLabel(String label) {
  final String cleaned = label.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '');
  if (cleaned.isEmpty) return 'local';
  return cleaned.length > 40 ? cleaned.substring(0, 40) : cleaned;
}

void main(List<String> args) {
  try {
    _run(args);
  } on Object catch (error) {
    stderr.writeln('build_web_service_worker: $error');
    exitCode = 1;
  }
}

void _run(List<String> args) {
  String buildDir = defaultBuildDir;
  String templatePath = defaultTemplatePath;
  String label = '';
  bool requireCanvaskit = false;

  for (int i = 0; i < args.length; i++) {
    final String arg = args[i];
    if (arg == '--build-dir') {
      buildDir = _valueOf(args, ++i, arg);
    } else if (arg == '--template') {
      templatePath = _valueOf(args, ++i, arg);
    } else if (arg == '--label') {
      label = _valueOf(args, ++i, arg);
    } else if (arg == '--require-canvaskit') {
      requireCanvaskit = true;
    } else if (arg == '--help') {
      stdout.writeln(
        'Usage: dart run tool/build_web_service_worker.dart '
        '[--build-dir $defaultBuildDir] [--template $defaultTemplatePath] '
        '[--label <commit>] [--require-canvaskit]',
      );
      return;
    } else {
      throw StateError('Unknown argument: $arg');
    }
  }

  final File templateFile = File(templatePath);
  if (!templateFile.existsSync()) {
    throw StateError('Template not found: $templatePath');
  }

  final List<WebAsset> assets = readBuildAssets(Directory(buildDir));
  final ServiceWorkerBuild build = renderServiceWorker(
    template: templateFile.readAsStringSync(),
    assets: assets,
    label: label,
    requireCanvaskit: requireCanvaskit,
  );

  final List<String> written = <String>[];
  for (final String name in <String>[defaultOutputName, ...extraOutputNames]) {
    final File file = File('$buildDir/$name');
    file.writeAsStringSync(build.output);
    written.add(file.path);
  }

  final double megabytes = build.totalBytes / (1024 * 1024);
  stdout.writeln(
    'Service worker version ${build.version} '
    '(label: ${build.label}) — ${build.assets.length} file(s), '
    '${megabytes.toStringAsFixed(1)} MB.',
  );
  stdout.writeln('Wrote: ${written.join(', ')}');
}

String _valueOf(List<String> args, int index, String flag) {
  if (index >= args.length) {
    throw StateError('$flag needs a value.');
  }
  return args[index];
}
