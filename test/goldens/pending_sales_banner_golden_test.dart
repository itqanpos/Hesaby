// test/goldens/pending_sales_banner_golden_test.dart
//
// شريط «لسه ما اتزامنتش» فوق قايمة فواتير البيع: الشكل على ٣٩٠ في الحالتين
// (عادي، وفيه فاتورة محتاجة تدخل). اللقطة بتحمي إن الشريط ما يتكسفش في
// العرض الضيق (٣٩٠) وإن اللونين مختلفين.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/sales/domain/pending_sale_row.dart';
import 'package:hesabi/features/sales/presentation/widgets/pending_sales_banner.dart';

import 'golden_harness.dart';

PendingSaleRow _row({
  String id = 'u1',
  double total = 115,
  bool failed = false,
  String? error,
}) =>
    PendingSaleRow(
      clientUuid: id,
      saleDate: DateTime(2027, 1, 1, 20, 15),
      total: total,
      paidAmount: total,
      paymentStatus: 'paid',
      itemCount: 2,
      failed: failed,
      lastError: error,
    );

Future<void> _pump(WidgetTester tester, List<PendingSaleRow> rows) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.surface,
          // نفس شكل الصفحة: شريط فوق، وقايمة بتاخد الباقي.
          body: Padding(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                PendingSalesBanner(rows: rows),
                Expanded(
                  child: Container(color: AppColors.surfaceMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('شريط المعلّقة — ٣٩٠', (WidgetTester tester) async {
    await _pump(tester, <PendingSaleRow>[
      _row(),
      _row(id: 'u2', total: 240),
    ]);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pending_sales_banner_390.png'),
    );
  });

  testWidgets('شريط المعلّقة — فاتورة محتاجة تدخل ٣٩٠',
      (WidgetTester tester) async {
    await _pump(tester, <PendingSaleRow>[
      _row(id: 'u3', total: 90, failed: true, error: 'insufficient stock'),
    ]);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pending_sales_banner_failed_390.png'),
    );
  });
}
