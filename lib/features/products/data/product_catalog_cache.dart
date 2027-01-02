// lib/features/products/data/product_catalog_cache.dart
//
// كتالوج الأصناف على الجهاز.
//
// الكاشير أوفلاين بيفتح شاشة البيع: البحث، الباركود، السعر، والوحدات — كلها
// كانت بتيجي من `productsProvider` و`unitsProvider`، والاتنين قراءة شبكة
// صافية. يعني الشاشة بتفتح والكتالوج فاضي، ومفيش سطر يتضاف، والبيع واقف.
// (دي بالظبط «البيع مش شغال» حتى بعد ما التطبيق بقى يفتح.)
//
// نفس القاعدة المستخدمة في باقي الكاش: قراءة ناجحة بتتحفظ في الخلفية،
// وقراءة فاشلة بترجع آخر نسخة. لو مفيش نسخة، الخطأ بيطلع زي الأول.

import '../../../core/cache/json_local_cache.dart';
import '../domain/entities/product.dart';
import '../domain/entities/product_unit.dart';
import '../domain/entities/unit.dart';

/// بادئة أصناف الشركة.
const String productsCachePrefix = 'products';

/// بادئة وحدات الشركة.
const String unitsCachePrefix = 'units';

/// بادئة تحويلات صنف واحد.
const String productUnitsCachePrefix = 'product_units';

// ---------------------------------------------------------------------------
// الأصناف
// ---------------------------------------------------------------------------

Future<void> saveCachedProducts(
  JsonLocalCache cache, {
  required String companyId,
  required List<Product> products,
}) =>
    cache.saveList(
      prefix: productsCachePrefix,
      companyId: companyId,
      items: products.map(encodeProduct).toList(growable: false),
    );

List<Product>? loadCachedProducts(
  JsonLocalCache cache, {
  required String companyId,
}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: productsCachePrefix,
    companyId: companyId,
  );
  if (rows == null) return null;
  return rows
      .map(decodeProduct)
      .where((Product p) => p.id.isNotEmpty)
      .toList(growable: false);
}

Map<String, Object?> encodeProduct(Product product) => <String, Object?>{
      'id': product.id,
      'company_id': product.companyId,
      'category_id': product.categoryId,
      'default_unit_id': product.defaultUnitId,
      'name': product.name,
      'product_type': product.productType,
      'carton_capacity': product.cartonCapacity,
      'sku': product.sku,
      'barcode': product.barcode,
      'description': product.description,
      'cost_price': product.costPrice,
      'selling_price': product.sellingPrice,
      'min_selling_price': product.minSellingPrice,
      'max_selling_price': product.maxSellingPrice,
      'tax_rate': product.taxRate,
      'min_stock': product.minStock,
      'is_active': product.isActive,
      'created_at': product.createdAt.toIso8601String(),
      'updated_at': product.updatedAt.toIso8601String(),
    };

Product decodeProduct(Map<String, dynamic> row) => Product(
      id: (row['id'] as String?) ?? '',
      companyId: (row['company_id'] as String?) ?? '',
      categoryId: row['category_id'] as String?,
      defaultUnitId: (row['default_unit_id'] as String?) ?? '',
      name: (row['name'] as String?) ?? '',
      productType: (row['product_type'] as String?) ?? 'standard',
      cartonCapacity: (row['carton_capacity'] as num?)?.toInt() ?? 0,
      sku: row['sku'] as String?,
      barcode: row['barcode'] as String?,
      description: row['description'] as String?,
      costPrice: _double(row['cost_price']),
      sellingPrice: _double(row['selling_price']),
      minSellingPrice: _doubleOrNull(row['min_selling_price']),
      maxSellingPrice: _doubleOrNull(row['max_selling_price']),
      taxRate: _doubleOrNull(row['tax_rate']),
      minStock: _doubleOrNull(row['min_stock']),
      isActive: row['is_active'] != false,
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
    );

// ---------------------------------------------------------------------------
// الوحدات
// ---------------------------------------------------------------------------

Future<void> saveCachedUnits(
  JsonLocalCache cache, {
  required String companyId,
  required List<Unit> units,
}) =>
    cache.saveList(
      prefix: unitsCachePrefix,
      companyId: companyId,
      items: units.map(encodeUnit).toList(growable: false),
    );

List<Unit>? loadCachedUnits(
  JsonLocalCache cache, {
  required String companyId,
}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: unitsCachePrefix,
    companyId: companyId,
  );
  if (rows == null) return null;
  return rows.map(decodeUnit).where((Unit u) => u.id.isNotEmpty).toList(
        growable: false,
      );
}

Map<String, Object?> encodeUnit(Unit unit) => <String, Object?>{
      'id': unit.id,
      'company_id': unit.companyId,
      'name': unit.name,
      'symbol': unit.symbol,
      'is_active': unit.isActive,
      'created_at': unit.createdAt.toIso8601String(),
      'updated_at': unit.updatedAt.toIso8601String(),
    };

Unit decodeUnit(Map<String, dynamic> row) => Unit(
      id: (row['id'] as String?) ?? '',
      companyId: (row['company_id'] as String?) ?? '',
      name: (row['name'] as String?) ?? '',
      symbol: row['symbol'] as String?,
      isActive: row['is_active'] != false,
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
    );

// ---------------------------------------------------------------------------
// تحويلات الصنف (الوحدة → الكمية)
// ---------------------------------------------------------------------------

/// بادئة خاصة بصنف واحد: الكاش مقسوم بالصنف لأن الاستهلاك في شاشة البيع
/// صنف صنف، ومفيش داعي نحمّل تحويلات الشركة كلها.
String productUnitsCachePrefixFor(String productId) =>
    '$productUnitsCachePrefix.$productId';

Future<void> saveCachedProductUnits(
  JsonLocalCache cache, {
  required String companyId,
  required String productId,
  required List<ProductUnit> units,
}) =>
    cache.saveList(
      prefix: productUnitsCachePrefixFor(productId),
      companyId: companyId,
      items: units.map(encodeProductUnit).toList(growable: false),
    );

List<ProductUnit>? loadCachedProductUnits(
  JsonLocalCache cache, {
  required String companyId,
  required String productId,
}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: productUnitsCachePrefixFor(productId),
    companyId: companyId,
  );
  if (rows == null) return null;
  return rows
      .map(decodeProductUnit)
      .where((ProductUnit u) => u.id.isNotEmpty && u.productId == productId)
      .toList(growable: false);
}

Map<String, Object?> encodeProductUnit(ProductUnit unit) => <String, Object?>{
      'id': unit.id,
      'company_id': unit.companyId,
      'product_id': unit.productId,
      'unit_id': unit.unitId,
      'conversion_factor': unit.conversionFactor,
      'selling_price': unit.sellingPrice,
      'min_selling_price': unit.minSellingPrice,
      'max_selling_price': unit.maxSellingPrice,
      'created_at': unit.createdAt.toIso8601String(),
      'updated_at': unit.updatedAt.toIso8601String(),
    };

ProductUnit decodeProductUnit(Map<String, dynamic> row) => ProductUnit(
      id: (row['id'] as String?) ?? '',
      companyId: (row['company_id'] as String?) ?? '',
      productId: (row['product_id'] as String?) ?? '',
      unitId: (row['unit_id'] as String?) ?? '',
      conversionFactor: _double(row['conversion_factor']),
      sellingPrice: _doubleOrNull(row['selling_price']),
      minSellingPrice: _doubleOrNull(row['min_selling_price']),
      maxSellingPrice: _doubleOrNull(row['max_selling_price']),
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
    );

double _double(Object? value) => (value as num?)?.toDouble() ?? 0;

double? _doubleOrNull(Object? value) => (value as num?)?.toDouble();

DateTime _date(Object? value) =>
    DateTime.tryParse((value as String?) ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0);
