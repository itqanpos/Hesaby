// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/report_title_before_after_manual.dart
//
// بيرسم أربع شرايط على عرض 390 في صورة واحدة: عنوان التقرير وعنوان الفاتورة،
// كل واحد «قبل» (Text عادي بيتقطع) و«بعد» (ReportPageTitle بيصغر).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/reports/domain/entities/report_period.dart';
import 'package:hesabi/features/reports/presentation/widgets/report_page_title.dart';
import 'package:hesabi/features/reports/presentation/widgets/report_period_selector.dart';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
    final File file = File('assets/fonts/$name');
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

Widget _label(String text, Color color) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: color.withAlpha(28),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );

Widget _reportBar({required bool fixed}) => AppBar(
      leading: const BackButton(),
      title: fixed
          ? const ReportPageTitle('المنتجات الأكثر مبيعًا')
          : const Text('المنتجات الأكثر مبيعًا'),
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
    );

Widget _invoiceBar({required bool fixed}) => AppBar(
      leading: const BackButton(),
      title: fixed
          ? const ReportPageTitle('INV-2026-000123-01')
          : const Text('INV-2026-000123-01'),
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
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('titles before and after at 390', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 2, 400 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _cairoTheme(),
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _label('قبل — عنوان التقرير عند 390', Colors.red),
                  SizedBox(height: 56, child: _reportBar(fixed: false)),
                  const SizedBox(height: 8),
                  _label('بعد — عنوان التقرير عند 390', Colors.green),
                  SizedBox(height: 56, child: _reportBar(fixed: true)),
                  const SizedBox(height: 12),
                  _label('قبل — عنوان الفاتورة عند 390 (رقم أطول زي أرقام العملاء)', Colors.red),
                  SizedBox(height: 56, child: _invoiceBar(fixed: false)),
                  const SizedBox(height: 8),
                  _label('بعد — عنوان الفاتورة عند 390 (نفس الرقم)', Colors.green),
                  SizedBox(height: 56, child: _invoiceBar(fixed: true)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/report_title_before_after_390.png'),
    );
  });
}
