// test/goldens/returns_cancel_action_golden_test.dart
//
// «إلغاء المرتجع» على صف قايمة المرتجعات.
//
// الباج: القايمة كان فيها زر طباعة بس (و«حذف المسودة» للمسودة)، فالمرتجع
// المؤكد بالغلط مفيش طريقة تلغيه من القايمة — كان لازم تفتح الفاتورة.
//
// البيانات مزيّفة — الغرض تثبيت وجود الإجراء مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/presentation/pages/returns_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

import 'package:hesabi/core/time/app_clock.dart';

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
      customerId: null,
    );

class _FakeReturns extends ReturnsNotifier {
  _FakeReturns(this._rows);
  final List<SaleReturn> _rows;
  @override
  Future<List<SaleReturn>> build() async => _rows;
}

void main() {
  setUpAll(loadGoldenFonts);

  // الساعة مثبّتة: اللقطات متولّدة على ٢٠٢٦-٠١-٠١، والفترة الافتراضية
  // في الشاشة بتتحسب من «النهارده» — من غير التثبيت الاختبار بيفشل أول
  // ما السنة تتغيّر.
  setUp(() => AppClock.freeze(DateTime(2026, 12, 27)));
  tearDown(AppClock.reset);

  testWidgets('المرتجعات — إلغاء المرتجع على الصف المؤكد', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const ReturnsPage(),
      overrides: <Override>[
        returnsProvider.overrideWith(
          () => _FakeReturns(<SaleReturn>[
            _ret('r1', 'RET-0001', ReturnStatus.confirmed),
            _ret('r2', 'RET-0002', ReturnStatus.cancelled),
          ]),
        ),
      ],
    );

    // المؤكد عنده «المزيد» فيه الإلغاء، والملغي مالوش أي إجراء.
    expect(find.byTooltip('المزيد'), findsOneWidget);
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء المرتجع'), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/returns_cancel_action_390.png'),
    );
  });
}
