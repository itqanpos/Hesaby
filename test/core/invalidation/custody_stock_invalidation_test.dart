// دايلوج التحويل بيقرا رصيد المخزن من `warehouseStockProvider` بتاع العهدة
// (قايمة أصناف)، وهو مزوّد تاني غير بتاع نقطة البيع. من غير ما يبقى في قايمة
// الإبطال، التحويل بيكتب الحركة والدايلوج بيفضل على رقم قبل التحويل.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/invalidation/data_invalidation.dart';
import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';

void main() {
  testWidgets('حركة مخزون بتجدّد رصيد المخزن في العهدة',
      (WidgetTester tester) async {
    int calls = 0;
    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          warehouseStockProvider.overrideWith(
            (Ref ref, String warehouseId) async {
              calls++;
              return const <WarehouseStockItem>[];
            },
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                capturedRef = ref;
                ref.watch(warehouseStockProvider('wh1'));
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);

    DataInvalidation.afterStockMovement(capturedRef);
    await tester.pumpAndSettle();

    expect(calls, 2, reason: 'رصيد المخزن في العهدة ما اتجدّدش بعد حركة المخزون');
  });
}
