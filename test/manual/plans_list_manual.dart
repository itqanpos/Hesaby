// Manual render harness — NOT named *_test.dart, so CI never runs it.
//
//   flutter test test/manual/plans_list_manual.dart
//
// قايمة الباقات لوحدها بعرض 390 — من غير AppShell ومن غير realtime، عشان
// الصورة تطلع في ثانية بدل ما الشل يعلّق الاختبار.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/plan_offer.dart';
import 'package:hesabi/features/companies/presentation/pages/renewal_plans_page.dart';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();
  final File icons = File(
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

ThemeData _cairoTheme() {
  final ThemeData base = AppTheme.light();
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Cairo'),
  );
}

const List<PlanOffer> _offers = <PlanOffer>[
  PlanOffer(
    code: 'shop_monthly',
    planRowId: 'p1',
    label: 'المحل — شهري',
    name: 'المحل',
    price: 299,
    maxDevices: 3,
  ),
  PlanOffer(
    code: 'merchant_monthly',
    planRowId: 'p2',
    label: 'التاجر — شهري',
    name: 'التاجر',
    price: 449,
    maxDevices: 5,
  ),
  PlanOffer(
    code: 'distributor_monthly',
    planRowId: 'p3',
    label: 'الموزع — شهري',
    name: 'الموزع',
    price: 599,
    maxDevices: 6,
  ),
];

void main() {
  setUpAll(_loadFonts);

  testWidgets('قايمة الباقات — الباقة الحالية القديمة فوق', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final GlobalKey boundaryKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _cairoTheme(),
        locale: const Locale('ar'),
        home: RepaintBoundary(
          key: boundaryKey,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                children: <Widget>[
                  const LegacyPlanCard(
                    label: 'الأساسية',
                    note: 'باقة قديمة مش معروضة للبيع — أقرب باقة ليك هي '
                        'المحل — 299 ج.م',
                  ),
                  for (final PlanOffer offer in _offers)
                    PlanCard(
                      offer: offer,
                      selected: false,
                      expanded: false,
                      collapsible: true,
                      onToggle: () {},
                      onSelect: () {},
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // toImage محتاج runAsync: من غيره بيعلّق لأن الـIO الحقيقي ممنوع في
    // الـfake async بتاع flutter_test.
    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary = boundaryKey.currentContext!
          .findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/plans-list-390.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
