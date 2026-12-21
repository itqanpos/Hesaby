// test/features/pos/pos_duplicate_unit_merge_test.dart
//
// شيت الوحدات في نقطة البيع: لما الكاشير يضيف نفس الصنف بنفس الوحدة تاني،
// لازم يتقاله إن الكمية زادت — قبل كده التنبيه كان بيطلع في مسار الوحدة
// الواحدة بس، والصنف اللي ليه أكتر من وحدة ما كانش بيقول حاجة.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/services/pos_product_add_flow.dart';

PosCartLine line({
  required String productId,
  required String unitId,
  required double quantity,
}) {
  return PosCartLine(
    productId: productId,
    productName: 'صنف $productId',
    unitId: unitId,
    unitName: unitId,
    conversionFactor: 1,
    quantity: quantity,
    unitPrice: 10,
  );
}

void main() {
  test('الوحدة نفسها اتزادت → البند بيترجع بالكمية الجديدة', () {
    final PosCart cart = PosCart(
      lines: <PosCartLine>[
        line(productId: 'p1', unitId: 'liter', quantity: 2),
      ],
    );
    final PosCartLine? merged = findMergedCartLine(
      cart,
      <String, double>{'p1|liter': 1},
      'p1',
    );
    expect(merged, isNotNull);
    expect(merged!.quantity, 2);
    expect(merged.unitName, 'liter');
  });

  test('وحدة تانية للصنف نفسه → مش تكرار، مفيش تنبيه', () {
    final PosCart cart = PosCart(
      lines: <PosCartLine>[
        line(productId: 'p1', unitId: 'liter', quantity: 1),
        line(productId: 'p1', unitId: 'jerrycan', quantity: 1),
      ],
    );
    expect(
      findMergedCartLine(cart, <String, double>{'p1|liter': 1}, 'p1'),
      isNull,
    );
  });

  test('صنف جديد خالص → مفيش تنبيه', () {
    final PosCart cart = PosCart(
      lines: <PosCartLine>[
        line(productId: 'p1', unitId: 'liter', quantity: 1),
      ],
    );
    expect(findMergedCartLine(cart, const <String, double>{}, 'p1'), isNull);
  });

  test('صنف تاني اتزوّد → مفيش تنبيه للصنف ده', () {
    final PosCart cart = PosCart(
      lines: <PosCartLine>[
        line(productId: 'p1', unitId: 'liter', quantity: 1),
        line(productId: 'p2', unitId: 'liter', quantity: 5),
      ],
    );
    expect(
      findMergedCartLine(cart, <String, double>{'p1|liter': 1}, 'p1'),
      isNull,
    );
  });

  test('الكمية ما اتغيرتش (الشيت اتقفل من غير إضافة) → مفيش تنبيه', () {
    final PosCart cart = PosCart(
      lines: <PosCartLine>[
        line(productId: 'p1', unitId: 'liter', quantity: 3),
      ],
    );
    expect(
      findMergedCartLine(cart, <String, double>{'p1|liter': 3}, 'p1'),
      isNull,
    );
  });
}
