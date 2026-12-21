// test/features/pos/pos_search_rank_test.dart
//
// نتايج البحث في نقطة البيع: الترتيب (من أول الاسم ← أي جزء ← الهيكل ←
// الكود/الباركود)، مفيش تكرار، والحد الأقصى 50.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_search_notifier.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';

Product _product(String id, String name, {String? sku, String? barcode}) {
  return Product(
    id: id,
    companyId: 'co-1',
    defaultUnitId: 'u1',
    name: name,
    sku: sku,
    barcode: barcode,
    costPrice: 5,
    sellingPrice: 10,
    isActive: true,
    createdAt: DateTime(2026, 12, 21),
    updatedAt: DateTime(2026, 12, 21),
  );
}

PosSearchEntry _entry(Product p) => PosSearchEntry(
      p,
      name: p.name,
      code: <String>[
        if ((p.sku ?? '').isNotEmpty) p.sku!,
        if ((p.barcode ?? '').isNotEmpty) p.barcode!,
      ].join(' '),
    );

class _FakeSearch extends PosSearchNotifier {
  _FakeSearch(this._query);
  final String _query;
  @override
  PosSearchState build() => PosSearchState(query: _query);
}

void main() {
  final List<PosSearchEntry> index = <PosSearchEntry>[
    _entry(_product('p1', 'شاي بسكويت', barcode: '6221001')),
    _entry(_product('p2', 'بسكويت شاي')),
    _entry(_product('p3', 'بسكويت سادة')),
    _entry(_product('p4', 'أحمد حسن')),
    _entry(_product('p5', 'سكّر ناعم')),
    _entry(_product('p6', 'أرز بسمتي', sku: 'SKU-ARZ')),
  ];

  test('بسكوت بيلاقي كل أصناف البسكويت، واللي من أول الاسم الأول', () {
    final List<Product> results = rankPosSearchResults(index, 'بسكوت');
    expect(results.map((Product p) => p.name).toList(), <String>[
      'بسكويت سادة',
      'بسكويت شاي',
      'شاي بسكويت',
    ]);
  });

  test('الترتيب: من أول الاسم قبل أي جزء قبل الهيكل', () {
    final List<Product> results = rankPosSearchResults(index, 'بسكويت');
    expect(results.first.name, 'بسكويت سادة');
    expect(results[1].name, 'بسكويت شاي');
    expect(results.last.name, 'شاي بسكويت');
  });

  test('احمد بيلاقي أحمد', () {
    final List<Product> results = rankPosSearchResults(index, 'احمد');
    expect(results.single.name, 'أحمد حسن');
  });

  test('سكر بيلاقي سكّر', () {
    final List<Product> results = rankPosSearchResults(index, 'سكر');
    expect(results.single.name, 'سكّر ناعم');
  });

  test('الكود بيتلاقى', () {
    final List<Product> results = rankPosSearchResults(index, 'SKU-ARZ');
    expect(results.single.id, 'p6');
  });

  test('مفيش نتايج مكررة لو الصنف طابق بأكتر من طريقة', () {
    final List<Product> results = rankPosSearchResults(index, 'بسكويت شاي');
    final Set<String> ids = results.map((Product p) => p.id).toSet();
    expect(ids.length, results.length);
  });

  test('الحد الأقصى 50 نتيجة', () {
    final List<PosSearchEntry> big = <PosSearchEntry>[
      for (int i = 0; i < 80; i++) _entry(_product('p$i', 'صنف رقم $i')),
    ];
    expect(rankPosSearchResults(big, 'صنف').length, 50);
  });

  test('استعلام فاضي مابيرجعش حاجة', () {
    expect(rankPosSearchResults(index, '   '), isEmpty);
  });

  test('المزوّد بيرتّب من الفهرس من غير أي شبكة', () {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        posSearchIndexProvider.overrideWithValue(index),
        posSearchProvider.overrideWith(() => _FakeSearch('بسكوت')),
      ],
    );
    addTearDown(container.dispose);

    final List<Product>? results =
        container.read(posSearchResultsProvider).valueOrNull;
    expect(results, isNotNull);
    expect(results!.first.name, 'بسكويت سادة');
    expect(results.length, 3);
  });
}
