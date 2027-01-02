// test/product_catalog_cache_test.dart
//
// كتالوج الأصناف على الجهاز.
//
// أوفلاين شاشة البيع بتفتح على كتالوج فاضي لو الأصناف والوحدات مش محفوظة:
// مفيش بحث، مفيش باركود، مفيش سطر يتضاف. والتحويلات (كرتونة = ١٢ قطعة) لو
// ضاعت، الكمية اللي تتحجز في المخزون تبقى غلط.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/core/cache/json_local_cache.dart';
import 'package:hesabi/features/products/data/product_catalog_cache.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/product_unit.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';

Product _product({String id = 'p-1'}) => Product(
      id: id,
      companyId: 'c-1',
      categoryId: 'cat-1',
      defaultUnitId: 'u-1',
      name: 'كشكول ٤٠ ورقة',
      productType: 'standard',
      cartonCapacity: 24,
      sku: 'SKU-1',
      barcode: '6221234567890',
      description: 'وصف',
      costPrice: 12,
      sellingPrice: 15.5,
      minSellingPrice: 13,
      maxSellingPrice: 20,
      taxRate: 14,
      minStock: 5,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 12, 1),
    );

Unit _unit({String id = 'u-1'}) => Unit(
      id: id,
      companyId: 'c-1',
      name: 'قطعة',
      symbol: 'pcs',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

ProductUnit _productUnit() => ProductUnit(
      id: 'pu-1',
      companyId: 'c-1',
      productId: 'p-1',
      unitId: 'u-2',
      conversionFactor: 12,
      sellingPrice: 180,
      minSellingPrice: 170,
      maxSellingPrice: 200,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Future<JsonLocalCache> _cache() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return JsonLocalCache(await SharedPreferences.getInstance());
}

void main() {
  group('الأصناف', () {
    test('كل الحقول بترجع زي ما هي', () async {
      final JsonLocalCache cache = await _cache();
      final Product product = _product();

      await saveCachedProducts(
        cache,
        companyId: 'c-1',
        products: <Product>[product],
      );

      final List<Product>? back =
          loadCachedProducts(cache, companyId: 'c-1');

      expect(back, <Product>[product]);
      // شركة تانية مالهاش أصناف هنا.
      expect(loadCachedProducts(cache, companyId: 'c-2'), isNull);
    });

    test('الحقول الفاضية بتفضل فاضية', () async {
      final JsonLocalCache cache = await _cache();
      final Product bare = Product(
        id: 'p-2',
        companyId: 'c-1',
        defaultUnitId: 'u-1',
        name: 'صنف',
        costPrice: 0,
        sellingPrice: 0,
        isActive: true,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      await saveCachedProducts(
        cache,
        companyId: 'c-1',
        products: <Product>[bare],
      );

      final Product back = loadCachedProducts(cache, companyId: 'c-1')!.single;
      expect(back.sku, isNull);
      expect(back.barcode, isNull);
      expect(back.minSellingPrice, isNull);
      expect(back.maxSellingPrice, isNull);
      expect(back.taxRate, isNull);
    });
  });

  group('الوحدات', () {
    test('بترجع زي ما هي', () async {
      final JsonLocalCache cache = await _cache();
      final Unit unit = _unit();

      await saveCachedUnits(cache, companyId: 'c-1', units: <Unit>[unit]);

      expect(loadCachedUnits(cache, companyId: 'c-1'), <Unit>[unit]);
      expect(loadCachedUnits(cache, companyId: 'c-2'), isNull);
    });
  });

  group('تحويلات الصنف', () {
    test('معامل التحويل والسعر بيرجعوا زي ما هم', () async {
      final JsonLocalCache cache = await _cache();
      final ProductUnit unit = _productUnit();

      await saveCachedProductUnits(
        cache,
        companyId: 'c-1',
        productId: 'p-1',
        units: <ProductUnit>[unit],
      );

      final List<ProductUnit>? back = loadCachedProductUnits(
        cache,
        companyId: 'c-1',
        productId: 'p-1',
      );

      expect(back, <ProductUnit>[unit]);
      expect(back!.single.conversionFactor, 12);
      // صنف تاني مابياخدش تحويلات الصنف ده.
      expect(
        loadCachedProductUnits(cache, companyId: 'c-1', productId: 'p-2'),
        isNull,
      );
    });
  });
}
