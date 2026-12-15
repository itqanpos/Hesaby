// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/cash_report_piasters_manual.dart
// الغرض: نشوف بعنينا هل شاشة تقرير الخزنة بتعرض القروش ولا بتقطعها.
// البند اللي شكّ فيه QA: «صافي التغيير 47,189.00» مقابل جدول 47,189.95.
// الأرقام هنا فيها كسور (.95 / .75) وبنقرا الريندر.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_reports_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_report_providers.dart';

Future<void> _loadFonts() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(path);
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();

  final Uint8List iconBytes = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
  await icons.load();
}

class _FakeReports extends CashReportsNotifier {
  @override
  Future<CashReportBundle> build() async {
    final CashReportPeriod period =
        CashReportPeriod.preset(CashReportPeriodType.thisMonth);
    return CashReportBundle(
      period: period,
      summary: const CashFlowSummary(
        openingBalance: 0.95,
        totalIn: 168064.95,
        totalOut: 120875.00,
        transactionCount: 42,
        cashIn: 167773.75,
        cashOut: 120874.75,
        cardIn: 291.20,
        cardOut: 0.25,
      ),
      byCategory: const <CashCategoryBreakdown>[
        CashCategoryBreakdown(
          categoryName: 'بيع نقدي',
          totalIn: 167773.75,
          totalOut: 0,
          count: 40,
        ),
        CashCategoryBreakdown(
          categoryName: 'مصروف',
          totalIn: 0,
          totalOut: 120875.00,
          count: 2,
        ),
      ],
      byAccount: const <CashAccountBreakdown>[
        CashAccountBreakdown(
          accountId: 'acc-1',
          accountName: 'الخزنة الرئيسية',
          totalIn: 167773.75,
          totalOut: 120875.00,
          count: 41,
        ),
        CashAccountBreakdown(
          accountId: 'acc-2',
          accountName: 'بطاقة',
          totalIn: 291.20,
          totalOut: 0,
          count: 1,
        ),
      ],
    );
  }
}

void main() {
  testWidgets('render cash report with piasters', (WidgetTester tester) async {
    await _loadFonts();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (MethodCall call) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (MethodCall call) async => 'wifi',
    );
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          cashReportsProvider.overrideWith(_FakeReports.new),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Cairo'),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar', 'EG'),
          supportedLocales: const <Locale>[Locale('ar', 'EG')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: CashReportsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/cash-report-piasters-1400x900.png'),
    );
  });
}
