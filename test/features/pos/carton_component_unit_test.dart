// وحدة المكوّن في الكرتونة المشكّلة:
//  * الوحدة بتتختار وقت بناء الكرتونة وبتتحفظ، والشيت بيستخدمها.
//  * الكمية اللي بيكتبها الكاشير بالوحدة دي، ومعامل التحويل بيتبعت معاها.
//  * الاسم المطبوع بيقول الوحدة: «2 كرتونة سكر بلدي».

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/shared/widgets/app_button.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_mixed_carton_sheet.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/product_unit.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/services/sale_print_actions.dart';

final DateTime _day = DateTime(2026, 12, 27);

Product _product({
  required String id,
  required String name,
  String defaultUnitId = 'u1',
  String type = 'standard',
  int capacity = 0,
}) =>
    Product(
      id: id,
      companyId: 'co1',
      defaultUnitId: defaultUnitId,
      name: name,
      costPrice: 10,
      sellingPrice: 20,
      isActive: true,
      createdAt: _day,
      updatedAt: _day,
      productType: type,
      cartonCapacity: capacity,
    );

Unit _unit(String id, String name) => Unit(
      id: id,
      companyId: 'co1',
      name: name,
      isActive: true,
      createdAt: _day,
      updatedAt: _day,
    );

final Product _carton = _product(
  id: 'carton',
  name: 'كرتونة مشكل',
  type: 'mixed_carton',
  capacity: 6,
);
final Product _sugar = _product(id: 'sugar', name: 'سكر بلدي');

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => <Product>[_carton, _sugar];
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[
        _unit('u1', 'كيس'),
        _unit('u2', 'كرتونة'),
      ];
}

class _FakeProductUnits extends ProductUnitsNotifier {
  @override
  Future<List<ProductUnit>> build(String id) async => id == 'sugar'
      ? <ProductUnit>[
          ProductUnit(
            id: 'pu1',
            companyId: 'co1',
            productId: 'sugar',
            unitId: 'u2',
            conversionFactor: 12,
            sellingPrice: 240,
            createdAt: _day,
            updatedAt: _day,
          ),
        ]
      : const <ProductUnit>[];
}

void main() {
  testWidgets('الشيت بيستخدم وحدة المكوّن المختارة ويعرض اسمها',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          productsProvider.overrideWith(_FakeProducts.new),
          unitsProvider.overrideWith(_FakeUnits.new),
          productUnitsProvider.overrideWith(_FakeProductUnits.new),
          // الصنف مسموح بوحدة «كرتونة» (u2) — مش وحدته الافتراضية «كيس».
          productAllowedComponentsProvider('carton')
              .overrideWith((Ref ref) async => <String, String>{'sugar': 'u2'}),
        ],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showPosMixedCartonSheet(
                      context: context,
                      product: _carton,
                    ),
                    child: const Text('فتح'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(ElevatedButton)),
    );

    await tester.tap(find.text('فتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // الوحدة المختارة ظاهرة جنب الصنف قبل أي كمية.
    expect(find.textContaining('كرتونة'), findsWidgets);

    // السعة 6: الكاشير لازم يكمّل 6 قطع قبل ما الإضافة تفتح.
    for (int i = 0; i < 6; i++) {
      await tester.tap(find.byIcon(Icons.add).last);
      await tester.pump();
    }

    expect(find.textContaining('6 من 6'), findsOneWidget);

    await tester.tap(find.byType(AppButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final PosCartLine line = container.read(posCartProvider).lines.single;
    final PosCartComponent component = line.components.single;
    expect(component.unitId, 'u2');
    expect(component.unitName, 'كرتونة');
    expect(component.conversionFactor, 12);
    expect(component.quantity, 6);
  });

  test('الاسم المطبوع بيقول الوحدة', () {
    const SaleItemComponent component = SaleItemComponent(
      productId: 'sugar',
      unitId: 'u2',
      quantity: 2,
    );
    final String label = receiptContentsEntry(
      component,
      <String, String>{'sugar': 'سكر بلدي'},
      <String, String>{'u2': 'كرتونة'},
    );
    expect(label, '2 كرتونة سكر بلدي');
  });
}
