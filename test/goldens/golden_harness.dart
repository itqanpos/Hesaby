// test/goldens/golden_harness.dart
//
// أساس واحد لكل Golden tests: مقاس واحد (390×844)، ثيم واحد، لغة واحدة،
// ونفس الخطوط — عشان الـgoldens مايبقوش هشّين بين جهاز وجهاز.
//
// تشغيل: flutter test test/goldens
// تحديث: flutter test --update-goldens test/goldens
//
// ملاحظة: خط الأيقونات بيتقرا من نسخة Flutter نفسها (FLUTTER_ROOT، أو مسار
// الـSDK المحلي)، فمفيش خطوط binary متحفوظة في الريبو.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/app/theme/app_theme.dart';

/// مقاس الشاشة المرجعي لكل goldens.
const Size kGoldenSize = Size(390, 844);

String? _flutterRoot() {
  final String? fromEnv = Platform.environment['FLUTTER_ROOT'];
  if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
  final String exe = Platform.resolvedExecutable;
  // <sdk>/bin/cache/dart-sdk/bin/dart
  final int idx = exe.indexOf('/bin/cache/dart-sdk');
  if (idx > 0) return exe.substring(0, idx);
  return null;
}

/// بيحمّل خط Cairo (من assets التطبيق) وخط أيقونات Material.
Future<void> loadGoldenFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(path);
    cairo.addFont(Future<ByteData>.value(data));
  }
  await cairo.load();

  final String? root = _flutterRoot();
  final File iconFont = File(
    '${root ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (!iconFont.existsSync()) {
    throw StateError(
      'خط الأيقونات مش موجود: ${iconFont.path}. شغّل من مسار Flutter SDK '
      'أو اضبط FLUTTER_ROOT.',
    );
  }
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(
    Future<ByteData>.value(
      ByteData.view(iconFont.readAsBytesSync().buffer),
    ),
  );
  await icons.load();
}

/// ثيم التطبيق الحقيقي بنفس الوضع المطلوب، بخط Cairo.
ThemeData _theme(Brightness brightness) {
  final ThemeData base =
      brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light();
  return base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'Cairo'));
}

/// بيجهّز الشاشة على المقاس والثيم واللغة المرجعيين.
///
/// [size] للشاشات العريضة (ديسكتوب): نفس الهارنس، مقاس مختلف — عشان الاختبار
/// يمشي على نفس مسار الشاشة الحقيقي بدل ما يختبر الودجت لوحده.
Future<void> pumpGolden(
  WidgetTester tester,
  Widget home, {
  List<Override> overrides = const <Override>[],
  Size size = kGoldenSize,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  // مفيش plugins في بيئة الاختبار: قنوات الاتصال بتترد عليها هنا عشان
  // الشاشة ما ترميش MissingPluginException.
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
    (MethodCall call) async => null,
  );
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/connectivity'),
    (MethodCall call) async => 'wifi',
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        // ثيم التطبيق الحقيقي مش ThemeData افتراضي: الافتراضي بياخد بنفسجي
        // Material، فأي رندر بيورّي لون زرار مش اللي المستخدم بيشوفه.
        theme: _theme(brightness),
        locale: const Locale('ar', 'EG'),
        supportedLocales: const <Locale>[Locale('ar', 'EG')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Directionality(textDirection: TextDirection.rtl, child: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
