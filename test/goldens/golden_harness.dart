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
// ignore: implementation_imports
import 'package:flutter_localizations/src/widgets_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/l10n/arabic_localizations.dart';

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
  /// `false` لما الشاشة تعرض spinner داير: `pumpAndSettle` بيستنى للأبد.
  bool settle = true,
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
          // نفس الـdelegates بتاعة التطبيق بالظبط: تست على ستاك ترجمة مختلف
          // عن اللي بيشتغل = تست على حاجة تانية.
          ArabicMaterialLocalizationsDelegate(),
          GlobalWidgetsLocalizations.delegate,
          ArabicCupertinoLocalizationsDelegate(),
        ],
        home: Directionality(textDirection: TextDirection.rtl, child: home),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// مقارنة golden بتسامح صريح للـanti-aliasing.
///
/// سبب المشكلة (#667): خط Cairo بيتحسب بـsub-pixel positioning، فبين رن وآخر
/// على نفس الكوميت بيطلع فرق 0.05–0.07% من البكسلات — سطور الحروف بس، من غير
/// أي تغيير في التصميم. الفشل ده كان بيوقف الـCI على الفاضي.
///
/// الحل: الخطوط مثبّتة (loadGoldenFonts) + سقف واضح للفرق. أي فرق فوق
/// [maxDiffPercent] بيفضل فاشل زي الأول، فالتست لسه بيمسك أي تغيير حقيقي في
/// الشكل. الصورة المرجعية نفسها ما اتلمستش.
class TolerantGoldenFileComparator extends GoldenFileComparator {
  TolerantGoldenFileComparator(this._inner, {this.maxDiffPercent = 0.5});

  final GoldenFileComparator _inner;

  /// أقصى نسبة بكسلات مختلفة مقبولة (٪ من إجمالي الصورة).
  final double maxDiffPercent;

  static final RegExp _pct = RegExp(r'Pixel test failed,\s*([0-9.]+)%');

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    try {
      return await _inner.compare(imageBytes, golden);
    } on FlutterError catch (error) {
      final RegExpMatch? m = _pct.firstMatch(error.message);
      if (m == null) rethrow;
      final double pct = double.parse(m.group(1)!);
      if (pct <= maxDiffPercent) {
        // ignore: avoid_print
        print('golden ${golden.path}: فرق $pct% (تحت السقف $maxDiffPercent%) — مقبول.');
        return true;
      }
      rethrow;
    }
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) =>
      _inner.update(golden, imageBytes);
}

/// بيلفّ المقارن الافتراضي بالتسامح الصريح، ويسيبه زي ما هو لو مش LocalFile.
void useTolerantGoldens({double maxDiffPercent = 0.5}) {
  final GoldenFileComparator base = goldenFileComparator;
  if (base is TolerantGoldenFileComparator) return;
  goldenFileComparator =
      TolerantGoldenFileComparator(base, maxDiffPercent: maxDiffPercent);
}
