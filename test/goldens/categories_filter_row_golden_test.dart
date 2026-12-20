// test/goldens/categories_filter_row_golden_test.dart
//
// قاعدة الزرار الواحد لشاشة التصنيفات على 390.
//
// الباج اللي اتصلح: الزرار كان بيتبني كـstatement وبيترمي، فماكانش بيظهر
// خالص لما فيه تصنيفات — كان بيبان في الحالة الفاضية بس.
//
// البيانات مزيّفة — الغرض تثبيت الشكل والقاعدة مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/products/domain/entities/category.dart';
import 'package:hesabi/features/products/presentation/pages/categories_page.dart';
import 'package:hesabi/features/products/presentation/providers/category_providers.dart';

import 'golden_harness.dart';

ProductCategory _category(String id, String name, int order) => ProductCategory(
      id: id,
      companyId: 'co-1',
      name: name,
      sortOrder: order,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeCategories extends CategoriesNotifier {
  _FakeCategories(this._rows);

  final List<ProductCategory> _rows;

  @override
  Future<List<ProductCategory>> build() async => _rows;
}

List<Override> _overrides(List<ProductCategory> rows) => <Override>[
      categoriesProvider.overrideWith(() => _FakeCategories(rows)),
    ];

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('التصنيفات — الزرار في صف الفلاتر على 390', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const CategoriesPage(),
      overrides: _overrides(<ProductCategory>[
        _category('1', 'تصنيف أول', 1),
        _category('2', 'تصنيف تاني', 2),
        _category('3', 'تصنيف تالت', 3),
      ]),
    );

    // زرار واحد، ظاهر فوق القايمة، والقايمة مش فاضية.
    expect(find.text('إضافة تصنيف'), findsOneWidget);
    expect(find.text('تصنيف أول'), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/categories_390.png'),
    );
  });

  testWidgets('التصنيفات — قايمة فاضية: زرار واحد بس', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const CategoriesPage(),
      overrides: _overrides(const <ProductCategory>[]),
    );

    expect(find.text('إضافة تصنيف'), findsOneWidget);
    expect(find.text('لا توجد تصنيفات'), findsOneWidget);
  });
}
