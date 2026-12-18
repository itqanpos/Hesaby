// Manual render harness — NOT named *_test.dart, so CI never runs it.
//
//   flutter test --update-goldens test/manual/renewal_plans_current_manual.dart
//
// شاشة تجديد الاشتراك بعرض 390: العميل على باقة «الأساسية» اللي مش في
// الكتالوج — لازم يشوف باقته الحالية + ملاحظة إنها قديمة وأقرب باقة ليه.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_subscription.dart';
import 'package:hesabi/features/companies/domain/entities/plan_offer.dart';
import 'package:hesabi/features/companies/presentation/pages/renewal_plans_page.dart';
import 'package:hesabi/features/companies/presentation/providers/plans_catalog_providers.dart';
import 'package:hesabi/features/companies/presentation/providers/subscription_providers.dart';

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
    packageKey: 'shop',
    billingCycle: PlanCycle.monthly,
    price: 299,
    currency: 'EGP',
    maxDevices: 3,
  ),
  PlanOffer(
    code: 'shop_yearly',
    planRowId: 'p2',
    label: 'المحل — سنوي',
    name: 'المحل',
    packageKey: 'shop',
    billingCycle: PlanCycle.yearly,
    price: 2990,
    currency: 'EGP',
    maxDevices: 3,
  ),
  PlanOffer(
    code: 'distributor_monthly',
    planRowId: 'p3',
    label: 'الموزع — شهري',
    name: 'الموزع',
    packageKey: 'distributor',
    billingCycle: PlanCycle.monthly,
    price: 599,
    currency: 'EGP',
    maxDevices: 6,
  ),
];

void main() {
  setUpAll(_loadFonts);

  testWidgets('تجديد الاشتراك — باقة قديمة مش في الكتالوج', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1900);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final CompanySubscription subscription = CompanySubscription.fromCompany(
      Company(
        id: 'c1',
        name: 'شركة اختبار',
        currency: 'EGP',
        timezone: 'Africa/Cairo',
        isActive: true,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
        planId: 'basic',
        subscriptionStatus: 'active',
        subscribedUntil: DateTime.now().add(const Duration(days: 40)),
      ),
    );

    final GlobalKey boundaryKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          plansCatalogProvider.overrideWith((Ref ref) async => _offers),
          subscriptionProvider.overrideWithValue(subscription),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _cairoTheme(),
          locale: const Locale('ar'),
          home: RepaintBoundary(
            key: boundaryKey,
            child: const Directionality(
              textDirection: TextDirection.rtl,
              child: RenewalPlansPage(),
            ),
          ),
        ),
      ),
    );
    // مفيش pumpAndSettle: الشل بيفتح قنوات realtime وسبينرز مابتخلصش.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    Object? err = tester.takeException();
    while (err != null) {
      // ignore: avoid_print
      print('RENDER ISSUE: $err');
      err = tester.takeException();
    }

    final RenderRepaintBoundary boundary = boundaryKey.currentContext!
        .findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage(pixelRatio: 2);
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/downloads/renewal-plans-current-390.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}
