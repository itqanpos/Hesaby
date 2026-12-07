// test/features/purchases/purchase_cart_line_tile_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_cart_line.dart';
import 'package:hesabi/features/purchases/presentation/widgets/purchase_cart_line_tile.dart';

void main() {
  const PurchaseCartLine line = PurchaseCartLine(
    productId: 'p1',
    productName: 'صنف تجريبي',
    unitId: 'u1',
    unitName: 'قطعة',
    conversionFactor: 1,
    quantity: 1,
    unitCost: 20,
  );

  Future<void> pumpTile(
    WidgetTester tester, {
    required void Function(double cost) onCost,
    required void Function(double quantity) onQuantity,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: PurchaseCartLineTile(
              line: line,
              onSetQuantity: (double q) {
                onQuantity(q);
                return true;
              },
              onSetCost: (double c) {
                onCost(c);
                return true;
              },
              onRemove: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('typing a cost commits it before submit or focus loss',
      (WidgetTester tester) async {
    double committedCost = 20;
    await pumpTile(
      tester,
      onCost: (double c) => committedCost = c,
      onQuantity: (_) {},
    );

    // Second text field on the row is the unit cost.
    final Finder costField = find.byType(TextField).at(1);
    await tester.enterText(costField, '25');
    await tester.pump();

    expect(
      committedCost,
      25,
      reason: 'a tap on "حفظ وتأكيد" right after typing must save 25, not 20',
    );
  });

  testWidgets('typing a quantity commits it before submit or focus loss',
      (WidgetTester tester) async {
    double committedQuantity = 1;
    await pumpTile(
      tester,
      onCost: (_) {},
      onQuantity: (double q) => committedQuantity = q,
    );

    final Finder quantityField = find.byType(TextField).first;
    await tester.enterText(quantityField, '3');
    await tester.pump();

    expect(committedQuantity, 3);
  });

  testWidgets('an unparsable cost is not committed', (WidgetTester tester) async {
    double committedCost = 20;
    await pumpTile(
      tester,
      onCost: (double c) => committedCost = c,
      onQuantity: (_) {},
    );

    final Finder costField = find.byType(TextField).at(1);
    await tester.enterText(costField, '.');
    await tester.pump();

    expect(committedCost, 20);
  });
}
