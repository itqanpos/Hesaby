// بعد اختيار صنف في نقطة البيع، التركيز لازم يروح لخانة الكمية كل مرة:
// صنف بوحدة واحدة وصنف بأكتر من وحدة زي بعض. قبل كده مسار الشيت بس كان
// بيروح للكمية، والإضافة المباشرة كانت بترجّع التركيز للبحث.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/services/pos_product_add_flow.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';

Product _product({String id = 'p1', String unitId = 'u1'}) => Product(
      id: id,
      companyId: 'co1',
      defaultUnitId: unitId,
      name: 'سكر بلدي',
      costPrice: 10,
      sellingPrice: 20,
      isActive: true,
      createdAt: DateTime(2026, 12, 27),
      updatedAt: DateTime(2026, 12, 27),
    );

void main() {
  test('على الموبايل: الإضافة المباشرة بتفتح كمية السطر', () {
    expect(
      posFocusLineKeyAfterAdd(
        compact: true,
        product: _product(),
        unitId: 'u1',
      ),
      'p1::u1',
    );
  });

  test('نفس المفتاح للصنف اللي بوحدة تانية', () {
    expect(
      posFocusLineKeyAfterAdd(
        compact: true,
        product: _product(unitId: 'u2'),
        unitId: 'u2',
      ),
      'p1::u2',
    );
  });

  test('الديسكتوب: التركيز يفضل في البحث للباركود', () {
    expect(
      posFocusLineKeyAfterAdd(
        compact: false,
        product: _product(),
        unitId: 'u1',
      ),
      isNull,
    );
  });
}
