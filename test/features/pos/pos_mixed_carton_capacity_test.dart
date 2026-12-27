// سعة الكرتونة وقائمة الأصناف المسموحة:
//  * السعة صفر = بلا حد.
//  * السعة 6 = الكاشير ما يقدرش يعدّي 6 قطع.
//  * الصنف اللي برّه القائمة المسموحة مش بيتعرض أصلًا.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/products/domain/entities/product.dart';

Product _product({
  required String id,
  String type = 'standard',
  int capacity = 0,
}) =>
    Product(
      id: id,
      companyId: 'co1',
      defaultUnitId: 'u1',
      name: 'صنف $id',
      costPrice: 10,
      sellingPrice: 20,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      productType: type,
      cartonCapacity: capacity,
    );

void main() {
  test('الكرتونة بسعة 6 بتبان بسعة محددة', () {
    final Product carton =
        _product(id: 'c1', type: 'mixed_carton', capacity: 6);
    expect(carton.isMixedCarton, isTrue);
    expect(carton.hasCartonCapacity, isTrue);
    expect(carton.cartonCapacity, 6);
  });

  test('السعة صفر = بلا حد', () {
    final Product carton = _product(id: 'c2', type: 'mixed_carton');
    expect(carton.hasCartonCapacity, isFalse);
  });

  test('فلترة الأصناف المسموحة', () {
    final List<Product> all = <Product>[
      _product(id: 'a'),
      _product(id: 'b'),
      _product(id: 'c'),
    ];
    const Set<String> allowed = <String>{'a', 'c'};
    final List<Product> visible =
        all.where((Product p) => allowed.isEmpty || allowed.contains(p.id)).toList();
    expect(visible.map((Product p) => p.id), <String>['a', 'c']);
  });

  test('بلا قائمة مسموحة كل الأصناف بتتعرض', () {
    final List<Product> all = <Product>[_product(id: 'a'), _product(id: 'b')];
    const Set<String> allowed = <String>{};
    final List<Product> visible =
        all.where((Product p) => allowed.isEmpty || allowed.contains(p.id)).toList();
    expect(visible.length, 2);
  });
}
