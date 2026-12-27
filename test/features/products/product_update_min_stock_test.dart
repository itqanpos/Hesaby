// Regression: «الحد الأدنى للمخزون» كان بيتحفظ في الإنشاء وبس، لأن
// ProductRepositoryImpl.updateProduct كان بيستقبل minStock/clearMinStock
// وما يمرّرهومش للـdata source. التست بيقفل الحتة دي: أي حد يشيل
// التمرير تاني هيكسر التست.
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/products/data/datasources/product_remote_datasource.dart';
import 'package:hesabi/features/products/data/models/product_model.dart';
import 'package:hesabi/features/products/data/repositories/product_repository_impl.dart';

class _CapturingDataSource extends ProductRemoteDataSource {
  _CapturingDataSource() : super(null);

  double? capturedMinStock;
  bool? capturedClearMinStock;

  @override
  Future<ProductModel> updateProduct({
    required String productId,
    String? name,
    String? defaultUnitId,
    String? categoryId,
    bool clearCategory = false,
    String? sku,
    bool clearSku = false,
    String? barcode,
    bool clearBarcode = false,
    String? description,
    bool clearDescription = false,
    double? costPrice,
    double? sellingPrice,
    double? minSellingPrice,
    bool clearMinSellingPrice = false,
    double? taxRate,
    bool clearTaxRate = false,
    double? minStock,
    bool clearMinStock = false,
    bool? isActive,
    String? productType,
    int? cartonCapacity,
  }) async {
    capturedMinStock = minStock;
    capturedClearMinStock = clearMinStock;
    return ProductModel.fromMap(<String, dynamic>{
      'id': productId,
      'company_id': 'co1',
      'default_unit_id': 'u1',
      'name': name ?? 'صنف',
      'cost_price': 10,
      'selling_price': 15,
      'min_stock': minStock,
      'is_active': true,
      'created_at': '2026-12-19T00:00:00.000Z',
      'updated_at': '2026-12-19T00:00:00.000Z',
    });
  }
}

void main() {
  test('updateProduct بيمرّر min_stock للـdata source', () async {
    final _CapturingDataSource dataSource = _CapturingDataSource();
    final ProductRepositoryImpl repository = ProductRepositoryImpl(dataSource);

    await repository.updateProduct(productId: 'p1', minStock: 10);

    expect(dataSource.capturedMinStock, 10);
    expect(dataSource.capturedClearMinStock, false);
  });

  test('updateProduct بيمرّر مسح min_stock لما الخانة تتفضّى', () async {
    final _CapturingDataSource dataSource = _CapturingDataSource();
    final ProductRepositoryImpl repository = ProductRepositoryImpl(dataSource);

    await repository.updateProduct(productId: 'p1', clearMinStock: true);

    expect(dataSource.capturedMinStock, isNull);
    expect(dataSource.capturedClearMinStock, true);
  });
}
