// test/features/purchases/purchase_search_hides_cartons_test.dart
//
// الكرتونة المشكّلة مش بتتشرى كصنف: بتتكوّن من مكوّناتها وقت البيع، ومخزونها
// صفر. فبالبحث في فاتورة الشراء مش لازم تظهر. المكوّنات نفسها منتجات عادية
// ولازم تفضل ظاهرة وتتشرى عادي.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/product_unit.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/purchases/presentation/state/purchase_providers.dart';
import 'package:hesabi/features/purchases/presentation/state/purchase_search_notifier.dart';
import 'package:hesabi/features/purchases/presentation/widgets/purchase_results_list.dart';
import 'package:hesabi/features/purchases/presentation/widgets/purchase_search_field.dart';

const String _companyId = 'c1';
final DateTime _day = DateTime(2026, 12, 27);

Product _product(String id, String name, {String type = 'standard'}) => Product(
      id: id,
      companyId: _companyId,
      defaultUnitId: 'u1',
      name: name,
      costPrice: 10,
      sellingPrice: 15,
      productType: type,
      isActive: true,
      createdAt: _day,
      updatedAt: _day,
    );

final List<Product> _products = <Product>[
  _product('c1', 'كرتونة مشكل', type: 'mixed_carton'),
  _product('p1', 'سكر بلدي', type: 'standard'),
  _product('p2', 'أرز مصري', type: 'standard'),
];

final Unit _unit = Unit(
  id: 'u1',
  companyId: _companyId,
  name: 'كيس',
  isActive: true,
  createdAt: _day,
  updatedAt: _day,
);

class _Harness extends ConsumerWidget {
  const _Harness();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PurchaseSearchState search = ref.watch(purchaseSearchProvider);
    return MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Column(
            children: <Widget>[
              const PurchaseSearchField(),
              Expanded(
                child: search.isNotEmpty
                    ? const PurchaseResultsList()
                    : const Center(child: Text('ابحث عن منتج لإضافته إلى الفاتورة')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => _products;
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[_unit];
}

class _FakeProductUnits extends ProductUnitsNotifier {
  @override
  Future<List<ProductUnit>> build(String id) async => <ProductUnit>[];
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        productsProvider.overrideWith(_FakeProducts.new),
        unitsProvider.overrideWith(_FakeUnits.new),
        productUnitsProvider.overrideWith(_FakeProductUnits.new),
      ],
      child: const _Harness(),
    ),
  );
  // الـproviders بترجع Future، فمحتاج دورتين عشان الداتا توصل.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('الكرتونة المشكّلة مش بتظهر في بحث فاتورة الشراء',
      (WidgetTester tester) async {
    await _pump(tester);

    await _search(tester, 'كرتونة');

    expect(find.text('كرتونة مشكل'), findsNothing);
    expect(find.text('لا نتائج مطابقة. جرّب كلمة أخرى.'), findsOneWidget);
  });

  testWidgets('مكوّنات الكرتونة بتظهر وتتشرى عادي', (WidgetTester tester) async {
    await _pump(tester);

    await _search(tester, 'سكر');

    expect(find.text('سكر بلدي'), findsOneWidget);
    expect(find.text('لا نتائج مطابقة. جرّب كلمة أخرى.'), findsNothing);
  });

  testWidgets('بحث بيطابق الكرتونة والمكوّن بيرجّع المكوّن بس',
      (WidgetTester tester) async {
    await _pump(tester);

    // «مشكل» بتطابق «كرتونة مشكل» (كرتونة) و«سكر بلدي» و«أرز مصري» لأ —
    // فالبحث لازم يرجّع المكوّنات بس.
    await _search(tester, 'مشكل');

    expect(find.text('كرتونة مشكل'), findsNothing);
    expect(find.text('سكر بلدي'), findsNothing);
  });
}
