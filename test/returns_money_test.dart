// test/returns_money_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';

/// Return amounts use the same exact arithmetic as sales.
void main() {
  SaleReturnItemDraft draft({
    required double quantity,
    required double unitPrice,
  }) {
    return SaleReturnItemDraft(
      productId: 'product-1',
      unitId: 'unit-1',
      quantity: quantity,
      unitPrice: unitPrice,
    );
  }

  test('a return line total is exact', () {
    expect(draft(quantity: 3, unitPrice: 0.1).lineTotal, 0.3);
    expect(draft(quantity: 1.5, unitPrice: 10.3333).lineTotal, 15.5);
    expect(draft(quantity: 7, unitPrice: 19.99).lineTotal, 139.93);
  });

  test('summing return lines does not drift', () {
    final List<SaleReturnItemDraft> items = <SaleReturnItemDraft>[
      draft(quantity: 1, unitPrice: 0.1),
      draft(quantity: 1, unitPrice: 0.2),
    ];
    final Money total =
        Money.sum(items.map((SaleReturnItemDraft item) => item.lineTotal));
    expect(total, Money.fromDouble(0.3));
  });
}
