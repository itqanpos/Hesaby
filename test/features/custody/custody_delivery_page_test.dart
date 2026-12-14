// test/features/custody/custody_delivery_page_test.dart
//
// صفحة تسليم العهدة: المدير بيشوف المتاح في مخزن المصدر جنب كل صنف، بيزوّد
// بـ+، والملخص بيعرض عدد الأصناف والوحدات، والزر بيمنع التسليم لو مفيش حاجة
// متحددة. والتعديل مش بيتجاوز المتاح.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/pages/custody_delivery_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';

Widget _app() => ProviderScope(
      overrides: <Override>[
        warehouseStockProvider('w1').overrideWith(
          (Ref ref) async => const <WarehouseStockItem>[
            WarehouseStockItem(
              productId: 'p1',
              productName: 'أرز مصري',
              unitName: 'كجم',
              quantityOnHand: 12,
            ),
            WarehouseStockItem(
              productId: 'p2',
              productName: 'زيت عافية',
              unitName: 'لتر',
              quantityOnHand: 8,
            ),
          ],
        ),
      ],
      child: const MaterialApp(
        home: CustodyDeliveryPage(
          repId: 'rep-1',
          repName: 'أحمد مصطفي',
          sourceWarehouseId: 'w1',
          sourceWarehouseName: 'المخزن الرئيسي',
        ),
      ),
    );

void main() {
  testWidgets('the page lists the source warehouse with what is available', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.textContaining('تسليم عهدة — أحمد مصطفي'), findsOneWidget);
    expect(find.text('أرز مصري'), findsOneWidget);
    expect(find.text('المتاح 12'), findsOneWidget);
    expect(find.text('0 صنف · 0 وحدة'), findsOneWidget);
    expect(find.text('تسليم 0 صنف للمندوب'), findsOneWidget);
  });

  testWidgets('adding an item updates the summary and the button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ أضف').first);
    await tester.pumpAndSettle();

    expect(find.text('صنف واحد · وحدة واحدة'), findsOneWidget);
    expect(find.text('تسليم صنف واحد للمندوب'), findsOneWidget);
  });

  testWidgets('the quantity cannot go past what the warehouse has', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ أضف').first);
    await tester.pumpAndSettle();

    // أرز مصري متاح 12: 12 زيادة من 1 = 13 مرفوضة.
    for (int i = 0; i < 12; i++) {
      await tester.tap(find.byTooltip('زوّد الكمية').first);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('صنف واحد · 12 وحدة'), findsOneWidget);
    expect(find.textContaining('فقط'), findsWidgets);
  });
}
