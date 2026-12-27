// Manual render harness — NOT named *_test.dart, so CI never runs it.
//
//   flutter test test/manual/plans_copy_manual.dart
//
// معاينة ٣٩٠ لشاشة الباقات: كروت المحل / المحل بلس / التاجر + سطر الحدود
// الجديد، بنفس الودجت الحقيقي (PlanCard) ونفس ستايل السطر اللي في الصفحة.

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

// نفس أرقام الكتالوج الحقيقية بعد ما «المحل بلس» نزلت في القاعدة.
const List<PlanOffer> _offers = <PlanOffer>[
  PlanOffer(
    code: 'shop_monthly',
    planRowId: 'p1',
    label: 'المحل — شهري',
    name: 'shop_monthly',
    packageKey: 'shop',
    billingCycle: PlanCycle.monthly,
    price: 299,
    maxUsers: 2,
    maxBranches: 1,
    maxReps: 0,
    maxInvoicesMonth: 2000,
    maxDevices: 3,
  ),
  PlanOffer(
    code: 'shop_plus_monthly',
    planRowId: 'p4',
    label: 'المحل بلس — شهري',
    name: 'shop_plus_monthly',
    packageKey: 'shop_plus',
    billingCycle: PlanCycle.monthly,
    price: 499,
    maxUsers: 3,
    maxBranches: 1,
    maxReps: 2,
    maxInvoicesMonth: 6000,
    maxDevices: 5,
  ),
  PlanOffer(
    code: 'merchant_monthly',
    planRowId: 'p2',
    label: 'التاجر — شهري',
    name: 'merchant_monthly',
    packageKey: 'merchant',
    billingCycle: PlanCycle.monthly,
    price: 699,
    maxUsers: 5,
    maxBranches: 3,
    maxReps: 3,
    maxInvoicesMonth: 10000,
    maxDevices: 8,
  ),
];

void main() {
  setUpAll(_loadFonts);

  testWidgets('شاشة الباقات — سطر الحدود الجديد بعرض ٣٩٠', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(780, 900);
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
            child: Builder(
              builder: (BuildContext context) => Scaffold(
                body: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  children: <Widget>[
                    for (final PlanOffer offer in _offers)
                      PlanCard(
                        offer: offer,
                        selected: false,
                        expanded: false,
                        collapsible: true,
                        onToggle: () {},
                        onSelect: () {},
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'الحدود بتتطبق: الإضافة فوق الحد بتتوقف لحد ما ترفع '
                        'الباقة أو تحذف حاجة. البيع والطباعة شغالين عادي.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary = boundaryKey.currentContext!
          .findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/plans-copy-390.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
