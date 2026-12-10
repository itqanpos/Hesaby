// test/purchase_cart_edit_test.dart
//
// The purchase cart shows quantity and unit cost as plain numbers that turn
// into inline fields when tapped. These tests pin the behaviour behind that:
// a typed value reaches the cart and the line total, a value typed and then
// left commits on focus loss, and an invalid value falls back to the last
// accepted one instead of corrupting the cart.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/purchases/presentation/state/purchase_providers.dart';
import 'package:hesabi/features/purchases/presentation/widgets/purchase_cart_list.dart';

final DateTime _t = DateTime(2026, 1, 1);

final Product _product = Product(
  id: 'p1',
  companyId: 'co',
  defaultUnitId: 'u1',
  name: 'خامات بلاستيك PET',
  costPrice: 62,
  sellingPrice: 80,
  isActive: true,
  createdAt: _t,
  updatedAt: _t,
);

final Unit _unit = Unit(
  id: 'u1',
  companyId: 'co',
  name: 'كرتونة',
  isActive: true,
  createdAt: _t,
  updatedAt: _t,
);

Future<ProviderContainer> _pumpCart(WidgetTester tester) async {
  final ProviderContainer container = ProviderContainer();
  addTearDown(container.dispose);

  container.read(purchaseCartProvider.notifier).addProduct(
        product: _product,
        unit: _unit,
        quantity: 60,
        unitCost: 62,
      );

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(
          body: SizedBox(height: 300, child: PurchaseCartList()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('typing a quantity commits it and recomputes the line total',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pumpCart(tester);

    expect(find.text('3,720.00'), findsOneWidget); // 60 × 62

    await tester.tap(find.byKey(const ValueKey<String>('cart-line-quantity')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '75');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(container.read(purchaseCartProvider).lines.single.quantity, 75);
    expect(find.text('4,650.00'), findsOneWidget); // 75 × 62
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a typed unit cost commits when the field loses focus',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pumpCart(tester);

    await tester.tap(find.byKey(const ValueKey<String>('cart-line-cost')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '70');
    await tester.tapAt(const Offset(4, 4)); // leave the field
    await tester.pumpAndSettle();

    expect(container.read(purchaseCartProvider).lines.single.unitCost, 70);
    expect(find.text('4,200.00'), findsOneWidget); // 60 × 70
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('an invalid quantity falls back to the accepted value',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pumpCart(tester);

    await tester.tap(find.byKey(const ValueKey<String>('cart-line-quantity')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(container.read(purchaseCartProvider).lines.single.quantity, 60);
    expect(find.text('3,720.00'), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
  });
}
