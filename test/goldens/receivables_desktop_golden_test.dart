// Golden لتقرير «المدينون» على شاشة عريضة (1440): نفس الصفحة الحقيقية، بس على
// مسار الديسكتوب (`ReportPageScaffold` → `DesktopReportView`).
//
// السبب: الـgolden بتاع 390 بيرسم الصفحة على مسار الموبايل، فرؤوس الأعمدة
// كانت بتظهر فيه وتغيب على الديسكتوب — الودجت كان شغال، اللي مش شغال هو
// النقل بين `ReportTable.showHeaders` و`ReportRowList`. الاختبار ده بيمشي على
// نفس المسار اللي المستخدم بيشوفه على شاشة عريضة.
//
// البيانات مزيّفة — الغرض تثبيت الشكل مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/reports/domain/entities/financial_reports.dart';
import 'package:hesabi/features/reports/presentation/pages/receivables_page.dart';
import 'package:hesabi/features/reports/presentation/providers/reports_providers.dart';

import 'golden_harness.dart';

/// مقاس ديسكتوب: فوق نقطة التحوّل اللي `context.isDesktopOrWider` بيقراها.
const Size kDesktopGoldenSize = Size(1440, 900);

class _FakeReceivables extends ReceivablesNotifier {
  @override
  Future<ReceivablesReport> build() async => const ReceivablesReport(
        items: <ReceivableItem>[
          ReceivableItem(
            customerId: 'c1',
            customerName: 'عميل رصيد ٨',
            phone: '01055550012',
            balance: 200,
          ),
          ReceivableItem(
            customerId: 'c2',
            customerName: 'عميل رصيد ٩',
            phone: '01055550020',
            balance: 200,
          ),
        ],
        totalBalance: 400,
        customerCount: 2,
      );
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('المدينون — رؤوس الأعمدة على الديسكتوب', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const ReceivablesPage(),
      size: kDesktopGoldenSize,
      overrides: <Override>[
        receivablesProvider.overrideWith(_FakeReceivables.new),
      ],
    );

    // الحارس الحقيقي: عنوان العمود لازم يبان على مسار الديسكتوب نفسه.
    expect(find.text('العميل'), findsOneWidget);
    expect(find.text('الرصيد'), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/receivables_desktop_1440.png'),
    );
  });
}
