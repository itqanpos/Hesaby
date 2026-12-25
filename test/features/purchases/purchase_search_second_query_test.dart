// test/features/purchases/purchase_search_second_query_test.dart
//
// باج: البحث في فاتورة الشراء بيشتغل مرة واحدة. بعد إضافة أول صنف، أي بحث
// تاني النتايج بتفضل فاضية واللوحة بترجع لرسالة «ابحث عن منتج».
//
// التست ده بيعيد نفس التتابع: بحث → إضافة → بحث تاني، وبيتأكد إن النتايج
// بتظهر تاني. لو رجع يقع، الباج رجع.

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
final DateTime _day = DateTime(2026, 12, 25);

Product _product(String id, String name, String unitId) => Product(
      id: id,
      companyId: _companyId,
      defaultUnitId: unitId,
      name: name,
      costPrice: 100,
      sellingPrice: 120,
      isActive: true,
      createdAt: _day,
      updatedAt: _day,
    );

final List<Product> _products = <Product>[
  _product('p1', 'أرز مصري 5 كيلو', 'u1'),
  _product('p2', 'سكر ناعم 1 كيلو', 'u1'),
];

final Unit _unit = Unit(
  id: 'u1',
  companyId: _companyId,
  name: 'كيس',
  isActive: true,
  createdAt: _day,
  updatedAt: _day,
);

/// نفس بنية الشاشة: خانة البحث فوق، وتحتها النتايج أو رسالة البحث.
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
              Text('QUERY=[${search.query}]'),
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

void main() {
  testWidgets('البحث بيشتغل تاني بعد إضافة أول صنف', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          purchaseSearchResultsProvider.overrideWith(
            (Ref ref) {
              final String q = ref.watch(purchaseSearchProvider).normalizedQuery;
              if (q.isEmpty) {
                return const AsyncData<List<Product>>(<Product>[]);
              }
              return AsyncData<List<Product>>(
                _products
                    .where((Product p) => p.name.toLowerCase().contains(q))
                    .toList(),
              );
            },
          ),
          unitsProvider.overrideWith(_FakeUnits.new),
          productUnitsProvider.overrideWith(_FakeProductUnits.new),
        ],
        child: const _Harness(),
      ),
    );
    await tester.pump();

    // ١) أول بحث
    await tester.enterText(find.byType(TextField), 'أرز');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // ignore: avoid_print
    print('WIDGETS: ' + tester.widgetList<Text>(find.byType(Text)).map((Text t) => t.data ?? '').where((String s) => s.isNotEmpty).join(' | '));
    expect(find.text('أرز مصري 5 كيلو'), findsOneWidget);

    // ٢) إضافة الصنف بالضغط على النتيجة
    await tester.tap(find.text('أرز مصري 5 كيلو'));
    await tester.pump(const Duration(milliseconds: 400));

    // ٣) بحث تاني — ده اللي كان بيعلّق
    await tester.enterText(find.byType(TextField), 'سكر');
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('سكر ناعم 1 كيلو'), findsOneWidget);
    expect(find.text('ابحث عن منتج لإضافته إلى الفاتورة'), findsNothing);
  });

  testWidgets('مسح الـprovider مش بيمسح اللي المستخدم بيكتبه', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        productsProvider.overrideWith(_FakeProducts.new),
        unitsProvider.overrideWith(_FakeUnits.new),
        productUnitsProvider.overrideWith(_FakeProductUnits.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const _Harness(),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'سكر');
    await tester.pump();

    // مسار الإضافة بينضّف الـprovider — نص المستخدم لازم يفضل.
    container.read(purchaseSearchProvider.notifier).clear();
    await tester.pump();

    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, 'سكر');
  });
}
