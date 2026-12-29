// lib/core/telemetry/telemetry.dart
//
// إرسال الأخطاء والقياسات وتسجيل الجهاز للوحة التحكم.
//
// كل حاجة هنا best-effort: لو الشبكة مقطوعة أو الدالة رفضت أو المستخدم مش
// مسجل دخول، التطبيق بيكمّل عادي ومفيش أي إعادة محاولة في حلقة. الدوال على
// القاعدة بترمي استثناء لو مش مسجل دخول، وليها سقف 300 خطأ و600 قياس في
// الساعة لكل مستخدم، فالإرسال الزيادة مش هيفيد.
//
// مفيش بيانات حساسة بتتبعت: المفاتيح اللي اسمها فيه كلمة سر أو توكن أو بطاقة
// بتتشال، والنصوص بتتقص، والستاك بيتبعت أول 20 سطر بس.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// اسم التطبيق زي ما بيتسجل في الجداول (`error_groups.app`).
const String kTelemetryApp = 'hesaby';

/// مفتاح معرّف الجهاز في التخزين المحلي.
const String _deviceKeyPref = 'telemetry.device_key';

abstract final class Telemetry {
  // ─── حدود محلية: مش بنغرق القاعدة ولا الشبكة ───────────────────────────
  static const int _maxErrorsPerSession = 25;
  static const int _maxPerfPerSession = 60;
  static const int _maxMessageChars = 500;
  static const int _maxStackChars = 4000;
  static const int _maxStringChars = 200;

  /// مفاتيح بتتشال من أي خريطة قبل الإرسال (كلمات سر، توكنات، بطاقات…).
  static const Set<String> _sensitiveKeys = <String>{
    'password', 'pass', 'pwd', 'secret', 'token', 'access_token',
    'refresh_token', 'authorization', 'auth', 'apikey', 'api_key',
    'card', 'card_number', 'pan', 'cvv', 'cvc', 'pin', 'otp',
    'session', 'cookie', 'private_key', 'credential', 'credentials',
  };

  static String? _appVersion;
  static String? _companyId;
  static String? _screen;

  static int _errorsSent = 0;
  static int _perfSent = 0;

  /// بصمات اتقالت في الجلسة دي؛ نفس الخطأ ما يتبعتش مرتين في نفس التشغيل.
  static final Set<String> _sentFingerprints = <String>{};

  static SupabaseClient? _clientOverride;

  /// للتجربة فقط: بيدّي العميل من غير Supabase.instance.
  @visibleForTesting
  static void debugSetClient(SupabaseClient? client) => _clientOverride = client;

  @visibleForTesting
  static void debugReset() {
    _appVersion = null;
    _companyId = null;
    _screen = null;
    _errorsSent = 0;
    _perfSent = 0;
    _sentFingerprints.clear();
    _clientOverride = null;
    _registerInFlight = null;
  }

  /// الشركة الحالية: بتتحدّث من شجرة الواجهات، وبتتبعت مع الحدث لو موجودة.
  static void setCompanyId(String? companyId) => _companyId = companyId;

  /// الشاشة الحالية: بتيجي من [TelemetryRouteObserver].
  static void setScreen(String? screen) => _screen = screen;

  static String? get screen => _screen;

  /// نسخة التطبيق من المنصة، مرة واحدة في عمر العملية.
  ///
  /// ليها سقف زمني لأنها بتتنادى من الإقلاع: على الويب `PackageInfo` بيجيب
  /// `version.json` بالشبكة (لحد 3 طلبات ورا بعض)، وطلب متعلّق من غير سقف
  /// كان بيمنع `runApp` والتطبيق يقعد على شاشة التحميل للأبد.
  static Future<void> warmUp() async {
    try {
      _appVersion ??= (await PackageInfo.fromPlatform()
              .timeout(const Duration(seconds: 3)))
          .version;
    } on Object {
      // على الويب أو في الاختبارات ممكن ما يجاوبش؛ مش مشكلة.
    }
  }

  /// نسخة التطبيق، بمحاولة تانية لو `warmUp` ما جابهاش.
  static Future<String?> _resolvedVersion() async {
    if (_appVersion != null) return _appVersion;
    try {
      _appVersion = (await PackageInfo.fromPlatform()
              .timeout(const Duration(seconds: 3)))
          .version;
    } on Object {
      // على الويب أو في الاختبارات ممكن ما يجاوبش؛ مش مشكلة.
    }
    return _appVersion;
  }

  static SupabaseClient? get _client {
    if (_clientOverride != null) return _clientOverride;
    try {
      return Supabase.instance.client;
    } on Object {
      return null;
    }
  }

  /// المستخدم مسجل دخول؟ الدوال بترفض غير المسجلين، فمفيش فايدة نجرّب.
  static bool get _ready {
    final SupabaseClient? client = _client;
    return client != null && client.auth.currentUser != null;
  }

  // ─── الأخطاء ────────────────────────────────────────────────────────────

  /// خطأ غير متوقع. بيرجع فورًا، والإرسال بيحصل في الخلفية.
  static void reportError(
    Object error,
    StackTrace? stack, {
    String? kind,
    String severity = 'error',
    Map<String, Object?>? context,
    String? screenOverride,
    String? messageOverride,
  }) {
    if (!_ready || _errorsSent >= _maxErrorsPerSession) return;

    final String message =
        _clip(messageOverride ?? error.toString(), _maxMessageChars);
    final String stackText = stack == null ? '' : _clipStack(stack.toString());
    final String errorKind = kind ?? error.runtimeType.toString();
    final String fingerprint = fingerprintOf(
      errorKind,
      message,
      stackText,
      screen: screenOverride ?? _screen,
    );
    if (!_sentFingerprints.add(fingerprint)) return;
    _errorsSent++;

    unawaited(_send('report_error', <String, dynamic>{
      'p_fingerprint': fingerprint,
      'p_message': message,
      'p_kind': errorKind,
      'p_severity': severity,
      'p_screen': screenOverride ?? _screen,
      'p_stack': stackText.isEmpty ? null : stackText,
      'p_app': kTelemetryApp,
      'p_app_version': _appVersion,
      'p_platform': _platform,
      'p_company_id': _companyId,
      'p_context': context == null ? null : sanitize(context),
    }));
  }


  /// فشل عملية بيع: SQLSTATE + اسم العملية، ومن غير أي بيانات عميل.
  ///
  /// ده اللي بيسمّي القيد اللي رفض البيعة على القاعدة من غير ما نفتح اللوج
  /// يدويًا. مفيش اسم عميل ولا معرّف ولا مبلغ: اللي بيتبعت كود القاعدة ونص
  /// القيد بس.
  static void reportSaleFailure(
    Object error,
    StackTrace? stack, {
    required String operation,
  }) {
    reportError(
      error,
      stack,
      kind: 'sale_failed',
      messageOverride: '$operation failed: ${saleFailureServerMessage(error)}',
      context: saleFailureContext(error, operation: operation),
    );
  }

  /// خطأ من إطار العمل. [FlutterErrorDetails] فيه الاستثناء والستاك والشاشة.
  static void reportFlutterError(FlutterErrorDetails details) {
    reportError(
      details.exception,
      details.stack,
      kind: 'flutter',
      context: details.library == null ? null : <String, Object?>{
        'library': details.library,
      },
    );
  }

  // ─── الأداء ─────────────────────────────────────────────────────────────

  /// قياس واحد بالمللي ثانية. القياسات قليلة ومقصودة، مش تليمتري على كل حاجة.
  static void reportPerf(
    String metric,
    Duration duration, {
    String? screen,
    Map<String, Object?>? meta,
  }) {
    if (!_ready || _perfSent >= _maxPerfPerSession) return;
    _perfSent++;
    unawaited(_send('report_perf', <String, dynamic>{
      'p_metric': metric,
      'p_value_ms': duration.inMilliseconds,
      'p_screen': screen ?? _screen,
      'p_app': kTelemetryApp,
      'p_app_version': _appVersion,
      'p_platform': _platform,
      'p_company_id': _companyId,
      'p_meta': meta == null ? null : sanitize(meta),
    }));
  }

  // ─── الجهاز ─────────────────────────────────────────────────────────────

  /// النداء اللي شغال دلوقتي، لو فيه.
  ///
  /// تسجيل الجهاز بيتنادى من تلات أماكن في نفس اللحظة تقريبًا: الإقلاع،
  /// استرجاع الجلسة، وبوابة حد الأجهزة. القياس على الويب (Performance API)
  /// ورّى تلات نداءات `rpc/register_device` ورا بعض في أول ثانيتين، وكل
  /// واحد فيهم رحلة شبكة كاملة على موبايل (~400ms). النداءات المتزامنة
  /// بقت تشترك في نفس الطلب؛ أي نداء جديد بعد ما يخلص بيروح للسيرفر عادي
  /// (مفيش كاش للنتيجة، عشان «شيل جهاز» يفتح المكان على طول).
  static Future<DeviceRegistrationOutcome>? _registerInFlight;

  /// بيرجّع نتيجة السيرفر بدل ما يبلعها: `deviceLimitExceeded` بتطلع true لما
  /// القاعدة ترفض الجهاز بحد الباقة (`device_limit_reached`)، والشل بيحجب
  /// الدخول على أساسها. أي فشل تاني (نت مقطوع، تايم أوت، خطأ غير متوقع)
  /// بيسيبها false عشان المستخدم ما يتقفلش بره التطبيق بسبب الشبكة.
  ///
  /// يسجّل الجهاز مرة واحدة لكل جهاز (upsert على (user_id, device_key))،
  /// والمفتاح بيتولّد مرة وبيتحفظ في التخزين المحلي فمش عشوائي كل تشغيل.
  static Future<DeviceRegistrationOutcome> registerDevice() {
    final Future<DeviceRegistrationOutcome>? pending = _registerInFlight;
    if (pending != null) return pending;
    final Future<DeviceRegistrationOutcome> future = _registerDeviceOnce();
    _registerInFlight = future;
    return future.whenComplete(() {
      _registerInFlight = null;
    });
  }

  static Future<DeviceRegistrationOutcome> _registerDeviceOnce() async {
    if (!_ready) return const DeviceRegistrationOutcome.unknown();
    try {
      final String key = await _deviceKey();
      final String version = _appVersion ??
          (await PackageInfo.fromPlatform()).version;
      _appVersion = version;
      await _client!.rpc<void>('register_device', params: <String, dynamic>{
        'p_device_key': key,
        'p_platform': _platform,
        'p_app': kTelemetryApp,
        'p_app_version': version,
      }).timeout(const Duration(seconds: 8));
      return const DeviceRegistrationOutcome.allowed();
    } on PostgrestException catch (error) {
      final String message = error.message.toLowerCase();
      final bool overLimit = error.code == '42501' &&
          (message.contains('device_limit_reached') ||
              message.contains('device_blocked'));
      return DeviceRegistrationOutcome(
        deviceLimitExceeded: overLimit,
        message: overLimit ? error.message : null,
      );
    } on Object {
      // نت مقطوع أو تايم أوت: مش بنقفل التطبيق.
      return const DeviceRegistrationOutcome.unknown();
    }
  }

  static Future<String> _deviceKey() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? stored = prefs.getString(_deviceKeyPref);
    if (stored != null && stored.length >= 8) return stored;
    final String key = const Uuid().v4();
    await prefs.setString(_deviceKeyPref, key);
    return key;
  }

  // ─── مساعدات قابلة للاختبار ─────────────────────────────────────────────

  /// تشيل من الرسالة اللي بيتغير كل مرة: الأرقام والمعرّفات والمسارات.
  static String normalizeMessage(String message) {
    return message
        .replaceAll(RegExp(r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
            r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'), '<uuid>')
        // أسماء مضغوطة في بناء الويب: minified:awf#3d4a1 — الاسم والهاش
        // بيتغيّروا مع كل بناء، فكانوا بيقسّموا نفس الخطأ لمجموعات مختلفة.
        .replaceAll(RegExp(r'minified:[A-Za-z0-9_$]+(#[0-9a-z]+)?'), '<minified>')
        .replaceAll(RegExp(r'#[0-9a-z]{4,}'), '<hash>')
        .replaceAll(RegExp(r'0x[0-9a-fA-F]+'), '<hex>')
        .replaceAll(RegExp(r'\b\d+(\.\d+)?\b'), '<n>')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// تشيل المفاتيح الحساسة وتقص النصوص، وتشتغل مع الخرايط المتداخلة.
  static Map<String, Object?> sanitize(Map<Object?, Object?> input) {
    final Map<String, Object?> out = <String, Object?>{};
    int added = 0;
    for (final MapEntry<Object?, Object?> entry in input.entries) {
      if (added >= 20) break;
      final String key = entry.key.toString();
      if (_sensitiveKeys.contains(key.toLowerCase())) {
        out[key] = '[redacted]';
        added++;
        continue;
      }
      out[key] = _sanitizeValue(entry.value, 0);
      added++;
    }
    return out;
  }

  static Object? _sanitizeValue(Object? value, int depth) {
    if (value == null || value is num || value is bool) return value;
    if (value is String) return _clip(value, _maxStringChars);
    if (depth >= 2) return _clip(value.toString(), _maxStringChars);
    if (value is Map<Object?, Object?>) return sanitize(value);
    if (value is Iterable<Object?>) {
      return value.take(20).map((Object? e) => _sanitizeValue(e, depth + 1)).toList();
    }
    return _clip(value.toString(), _maxStringChars);
  }

  static String _firstFrame(String stack) {
    for (final String line in stack.split('\n')) {
      final String trimmed = line.trim();
      if (trimmed.startsWith('#')) return trimmed;
    }
    return '';
  }

  static String _clipStack(String stack) {
    final List<String> lines = stack.split('\n').take(20).toList();
    return _clip(lines.join('\n'), _maxStackChars);
  }

  static String _clip(String value, int max) =>
      value.length <= max ? value : '${value.substring(0, max)}…';

  static String get _platform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'fuchsia',
    };
  }

  /// بصمة FNV-1a 32-bit، مرتين ببذرة مختلفة = 16 حرف hex.
  ///
  /// 64-bit مش ممكن على الويب: dart2js بيرفض الثوابت الأكبر من 2^53
  /// («integer literal can't be represented exactly in JavaScript»)، والـint
  /// في JS مفيش فيه تجاوز 64-bit. عشان النتيجة تبقى واحدة على الموبايل
  /// والويب، الضرب بيتم على نصفين 16-bit: كل ناتج وسيط أصغر من 2^53، فالـ
  /// double في JS بيمثله بالظبط، والـ& 0xFFFFFFFF بيقفل على 32-bit.
  static String fingerprintOf(
    String kind,
    String message,
    String stack, {
    String? screen,
  }) {
    final String firstFrame = _firstFrame(stack);
    final String where = (screen == null || screen.isEmpty) ? '' : '|$screen';
    final String basis =
        '$kind|${normalizeMessage(message)}|$firstFrame$where';
    return _fnv1a32(basis, 0x811c9dc5) + _fnv1a32(basis, 0x01000193);
  }

  static String _fnv1a32(String input, int basis) {
    int hash = basis;
    for (int i = 0; i < input.length; i++) {
      final int unit = input.codeUnitAt(i);
      hash = _fnvStep(hash, unit & 0xFF);
      hash = _fnvStep(hash, (unit >> 8) & 0xFF);
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// خطوة واحدة: hash = ((hash ^ byte) * 0x01000193) mod 2^32
  /// الضرب على نصفين عشان يفضل دقيق في JavaScript.
  static int _fnvStep(int hash, int byte) {
    final int mixed = hash ^ byte;
    final int low = mixed & 0xFFFF;
    final int high = (mixed >> 16) & 0xFFFF;
    final int product =
        (low * 0x01000193 + (((high * 0x01000193) & 0xFFFF) << 16));
    return product & 0xFFFFFFFF;
  }

  /// إرسال واحد، بلا إعادة محاولة، وبلا ما يوقف أي حاجة.
  static Future<void> _send(String fn, Map<String, dynamic> params) async {
    try {
      // الإقلاع بيحاول يجيب النسخة مرة واحدة، وعلى الويب `PackageInfo` ممكن
      // يفشل وقتها فتفضل null للأبد. بنحاول تاني هنا قبل الإرسال عشان كل
      // حدث يبقى معاه نسخة التطبيق اللي حصل فيها.
      if (params.containsKey('p_app_version') &&
          params['p_app_version'] == null) {
        params['p_app_version'] = await _resolvedVersion();
      }
      await _client
          ?.rpc<void>(fn, params: params)
          .timeout(const Duration(seconds: 8));
    } on Object {
      // مقصود: الفشل بيتساب. السقف والسجلات على القاعدة.
    }
  }
}

/// بيسجّل الشاشة الحالية وزمن فتحها.
///
/// الشاشة اللي المستخدم شايفها هي السياق اللي بيتبعت مع أي خطأ، وزن الفتح
/// هو القياس الوحيد للأداء اللي بيتاخد من غير كود في كل شاشة.
class TelemetryRouteObserver extends NavigatorObserver {
  final Map<Route<dynamic>, Stopwatch> _open = <Route<dynamic>, Stopwatch>{};

  GoRouter? _router;

  /// بيربط المراقب بالراوتر عشان يعرف المسار الحالي.
  ///
  /// الشاشات في التطبيق مسجّلة بمسارات مش بأسماء (`GoRoute(path: '/pos')`)،
  /// فـ`route.settings.name` بيكون null. من غير الربط ده، مفيش شاشة هتتبعت
  /// أصلًا ومفيش `screen_open` هيوصل.
  void attachRouter(GoRouter router) => _router = router;

  /// اسم الشاشة: الاسم الصريح لو موجود، وإلا نمط المسار (`/sales/:id`)،
  /// وإلا المسار الفعلي.
  String? _nameFor(Route<dynamic> route) {
    final String? explicit = route.settings.name;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final RouteMatchList? config = _router?.routerDelegate.currentConfiguration;
    if (config == null) return null;
    if (config.fullPath.isNotEmpty) return config.fullPath;
    return config.uri.path.isEmpty ? null : config.uri.path;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    final String? name = _nameFor(route);
    if (name == null) return;
    Telemetry.setScreen(name);
    final Stopwatch watch = Stopwatch()..start();
    _open[route] = watch;
    // أول إطار بعد الفتح = الشاشة ظهرت فعلًا.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!watch.isRunning) return;
      watch.stop();
      Telemetry.reportPerf('screen_open', watch.elapsed, screen: name);
    });
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _open.remove(route);
    Telemetry.setScreen(
      previousRoute == null ? null : _nameFor(previousRoute),
    );
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (newRoute != null) Telemetry.setScreen(_nameFor(newRoute));
  }
}

/// السياق اللي بيتبعت مع فشل البيع. مفصول عن الإرسال عشان يتختبر ويتأكد إنه
/// مفيهوش أي بيانات عميل.
Map<String, Object?> saleFailureContext(
  Object error, {
  required String operation,
}) {
  final String? sqlState = error is PostgrestException ? error.code : null;
  return <String, Object?>{
    'operation': operation,
    'sqlstate': sqlState,
  };
}

/// نص القيد من السيرفر (زي «violates check constraint ...»). الرسالة بس، مش
/// التفاصيل ولا الـhint، لأن التفاصيل ممكن تحمل مفاتيح صفوف.
String saleFailureServerMessage(Object error) {
  if (error is PostgrestException) return error.message;
  return error.runtimeType.toString();
}

/// نتيجة تسجيل الجهاز من مسار التتبع.
///
/// `deviceLimitExceeded` هي الوحيدة اللي بتوقف الدخول؛ أي حالة تانية بتسيب
/// التطبيق يشتغل عادي.
class DeviceRegistrationOutcome {
  const DeviceRegistrationOutcome({
    this.deviceLimitExceeded = false,
    this.message,
  });

  const DeviceRegistrationOutcome.allowed() : this();
  const DeviceRegistrationOutcome.unknown() : this();

  final bool deviceLimitExceeded;
  final String? message;
}
