// Manual harness — NOT *_test.dart.
//   flutter test test/manual/apploader_guard_manual.dart
//
// بيقيس حاجتين على AppLoader بعد حارس الارتفاع:
//  1) جوه Column (ارتفاع غير محدود) → بيرندر سكيلتون 110px بدل ما يرمي.
//  2) جوه Row في أب طويل (عرض غير محدود) → لسه بيرمي؟ (الفجوة اللي في الباتش)

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/widgets/app_loader.dart';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(name);
    cairo.addFont(Future<ByteData>.value(data));
  }
  await cairo.load();

  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File icons = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      Future<ByteData>.value(ByteData.view(icons.readAsBytesSync().buffer)),
    );
    await materialIcons.load();
  }
}

void main() {
  testWidgets('AppLoader inside a Column — 390', (WidgetTester tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final ThemeData base = AppTheme.light();
    await tester.pumpWidget(
      MaterialApp(
        theme: base.copyWith(
          textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
        ),
        debugShowCheckedModeBanner: false,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('قبل التحميل'),
                ),
                Padding(
                  padding: EdgeInsets.all(12),
                  child: AppLoader(),
                ),
                Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('بعد التحميل'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/apploader-in-column-390.png'),
    );
  });

  testWidgets('AppLoader inside a Row with a tall parent', (WidgetTester tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    Object? caught;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Row(
                children: <Widget>[
                  SizedBox(width: 80, child: Text('س')),
                  AppLoader(),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    } on Object catch (e) {
      caught = e;
    }
    // ignore: avoid_print
    print('ROW_CASE: ${caught == null ? "NO CRASH" : caught.toString().split("\n").first}');
  });
}
