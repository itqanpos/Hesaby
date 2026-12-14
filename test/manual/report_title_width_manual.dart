// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/report_title_width_manual.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/reports/domain/entities/report_period.dart';
import 'package:hesabi/features/reports/presentation/widgets/report_page_title.dart';
import 'package:hesabi/features/reports/presentation/widgets/report_period_selector.dart';

const String _cairoDir = 'assets/fonts';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
    final File file = File('$_cairoDir/$name');
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  final File icons = File(
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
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

Widget _app(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _cairoTheme(),
      locale: const Locale('ar'),
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    ),
  );
}

Future<void> _render(WidgetTester tester, double width, String file) async {
  tester.view.physicalSize = Size(width * 2, 700 * 2);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  // نفس شريط ReportPageScaffold بالحرف (العنوان + زرار الطباعة + زر المدى)،
  // من غير AppShell لأنها بتفتح بثّ بلَجِن مش موجود في الاختبار.
  await tester.pumpWidget(
    _app(
      Scaffold(
        appBar: AppBar(
          title: const ReportPageTitle('المنتجات الأكثر مبيعًا'),
          actions: <Widget>[
            IconButton(
              tooltip: 'طباعة',
              icon: const Icon(Icons.print_outlined),
              onPressed: () {},
            ),
            Center(
              child: ReportPeriodButton(
                period: ReportPeriod.thisMonth(),
                onPressed: () {},
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: const SizedBox.shrink(),
      ),
    ),
  );
  await tester.pumpAndSettle();

  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$file'));
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('report title at 390', (WidgetTester tester) async {
    await _render(tester, 390, 'report_title_390.png');
  });

  testWidgets('report title at 360', (WidgetTester tester) async {
    await _render(tester, 360, 'report_title_360.png');
  });

  // شريط شاشة تفاصيل الفاتورة كما هو في sale_detail_page: العنوان = رقم
  // الفاتورة، و3 أزرار (مرتجع، طباعة، مشاركة).
  testWidgets('invoice app bar at 390', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        Scaffold(
          appBar: AppBar(
            title: const Text('INV-2026-000123'),
            actions: <Widget>[
              IconButton(
                tooltip: 'إنشاء مرتجع',
                icon: const Icon(Icons.assignment_return_outlined),
                onPressed: () {},
              ),
              IconButton(
                tooltip: 'طباعة',
                icon: const Icon(Icons.print_outlined),
                onPressed: () {},
              ),
              IconButton(
                tooltip: 'مشاركة',
                icon: const Icon(Icons.ios_share),
                onPressed: () {},
              ),
            ],
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invoice_title_390.png'),
    );
  });
}
