// test/features/purchases/purchase_cart_line_tile_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_cart_line.dart';
import 'package:hesabi/features/purchases/presentation/state/purchase_providers.dart';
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

    // The cost reads as a plain number until it is tapped; the tap opens the
    // inline field in its place. `20.00` appears twice on the row (cost and
    // total), and the cost column comes first.
    await tester.tap(find.byKey(const ValueKey<String>('cart-line-cost')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '25');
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

    await tester.tap(find.byKey(const ValueKey<String>('cart-line-quantity')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '3');
    await tester.pump();

    expect(committedQuantity, 3);
  });

  testWidgets('an unparsable cost is not committed',
      (WidgetTester tester) async {
    double committedCost = 20;
    await pumpTile(
      tester,
      onCost: (double c) => committedCost = c,
      onQuantity: (_) {},
    );

    await tester.tap(find.byKey(const ValueKey<String>('cart-line-cost')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '.');
    await tester.pump();

    expect(committedCost, 20);
  });

  testWidgets('بعد إضافة صنف التركيز بيروح لخانة الكمية مش خانة البحث',
      (WidgetTester tester) async {
    double committedQuantity = 1;
    final FocusNode searchFocus = FocusNode();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          // زي ما `purchase_results_list` بيعمل بالظبط بعد الإضافة.
          focusedCartLineProvider.overrideWith((Ref ref) => line.key),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: <Widget>[
                TextField(focusNode: searchFocus, autofocus: true),
                PurchaseCartLineTile(
                  line: line,
                  onSetQuantity: (double q) {
                    committedQuantity = q;
                    return true;
                  },
                  onSetCost: (_) => true,
                  onRemove: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder quantityField = find.descendant(
      of: find.byKey(const ValueKey<String>('cart-line-quantity')),
      matching: find.byType(TextField),
    );
    expect(quantityField, findsOneWidget,
        reason: 'السطر الجديد لازم يفتح خانة الكمية للكتابة');
    expect(tester.widget<TextField>(quantityField).focusNode?.hasFocus, isTrue,
        reason: 'الكتابة بعد الإضافة لازم تروح للكمية، مش للبحث');
    expect(searchFocus.hasFocus, isFalse);

    await tester.enterText(quantityField, '7');
    await tester.pump();
    expect(committedQuantity, 7);
  });
}
