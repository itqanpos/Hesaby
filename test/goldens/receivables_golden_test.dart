// Golden لتقرير «المدينون» على 390: صف رؤوس فوق الأرقام (عميل / الهاتف /
// الرصيد) بدل رقم لوحده من غير لافتة.
//
// البيانات مزيّفة — الغرض تثبيت الشكل مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/reports/domain/entities/financial_reports.dart';
import 'package:hesabi/features/reports/presentation/pages/receivables_page.dart';
import 'package:hesabi/features/reports/presentation/providers/reports_providers.dart';

import 'golden_harness.dart';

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

  testWidgets('المدينون — صف رؤوس 390', (WidgetTester tester) async {
    await pumpGolden(
      tester,
      const ReceivablesPage(),
      overrides: <Override>[
        receivablesProvider.overrideWith(_FakeReceivables.new),
      ],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/receivables_390.png'),
    );
  });
}
