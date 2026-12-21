// test/goldens/returns_desktop_actions_golden_test.dart
//
// إجراءات المرتجع على الديسكتوب: اللوحة هي مكان الإجراءات، مفيش ⋯ على الصف.
//
// القاعدة:
//   مؤكد  → طباعة + إلغاء المرتجع
//   مسودة → طباعة + حذف المسودة
//   ملغي  → طباعة بس

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/presentation/pages/returns_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

import 'golden_harness.dart';

SaleReturn _ret(String id, String number, String status) => SaleReturn(
      id: id,
      companyId: 'co-1',
      branchId: 'br-1',
      returnDate: DateTime(2026, 12, 20, 10, 30),
      status: status,
      subtotal: 100,
      discount: 0,
      taxAmount: 0,
      total: 100,
      refundMethod: 'cash',
      createdAt: DateTime(2026, 12, 20, 10, 30),
      updatedAt: DateTime(2026, 12, 20, 10, 30),
      returnNumber: number,
    );

class _FakeReturns extends ReturnsNotifier {
  _FakeReturns(this._rows);
  final List<SaleReturn> _rows;
  @override
  Future<List<SaleReturn>> build() async => _rows;
}

Future<void> _pump(WidgetTester tester) async {
  await pumpGolden(
    tester,
    const ReturnsPage(),
    size: const Size(1280, 800),
    overrides: <Override>[
      returnsProvider.overrideWith(
        () => _FakeReturns(<SaleReturn>[
          _ret('r1', 'RET-0001', ReturnStatus.confirmed),
          _ret('r2', 'RET-0002', ReturnStatus.draft),
          _ret('r3', 'RET-0003', ReturnStatus.cancelled),
        ]),
      ),
    ],
  );
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('الديسكتوب — مؤكد عنده إلغاء', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0001').first);
    await tester.pumpAndSettle();

    // الاجراء مكتوب بنصه، مش ايقونة غامضة في كورنر اللوحة.
    expect(find.text('إلغاء المرتجع'), findsOneWidget);
    expect(find.byTooltip('إلغاء المرتجع'), findsOneWidget);
    expect(find.text('حذف المسودة'), findsNothing);
  });

  testWidgets('الديسكتوب — مسودة عندها حذف', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0002').first);
    await tester.pumpAndSettle();

    expect(find.text('حذف المسودة'), findsOneWidget);
    expect(find.byTooltip('حذف المسودة'), findsOneWidget);
    expect(find.text('إلغاء المرتجع'), findsNothing);
  });

  testWidgets('الديسكتوب — ملغي مالوش إجراء', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0003').first);
    await tester.pumpAndSettle();

    expect(find.text('إلغاء المرتجع'), findsNothing);
    expect(find.text('حذف المسودة'), findsNothing);
    expect(find.byTooltip('طباعة'), findsWidgets);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/returns_desktop_actions_1280.png'),
    );
  });

  testWidgets('الديسكتوب — رندر التأكيد على المؤكد', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0001').first);
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/returns_desktop_confirmed_1280.png'),
    );
  });

  testWidgets('الديسكتوب — رندر المسودة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0002').first);
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/returns_desktop_draft_1280.png'),
    );
  });
}
