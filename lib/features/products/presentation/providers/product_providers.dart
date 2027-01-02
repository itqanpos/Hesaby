// lib/features/products/presentation/providers/product_providers.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/datasources/product_remote_datasource.dart';
import '../../../../core/cache/json_local_cache.dart';
import '../../../../core/cache/local_cache_provider.dart';
import '../../data/product_catalog_cache.dart';
import '../../data/repositories/product_repository_impl.dart';
import '../../domain/entities/product.dart';
import '../../domain/entities/product_unit.dart';
import '../../domain/repositories/product_repository.dart';

final Provider<ProductRepository> productRepositoryProvider = Provider<ProductRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return ProductRepositoryImpl(ProductRemoteDataSource(client));
});

class ProductsNotifier extends AsyncNotifier<List<Product>> {
  @override
  Future<List<Product>> build() async {
    final String? companyId = ref.watch(companyContextProvider.select((CompanyContextState state) => state.currentCompany?.id));
    if (companyId == null) return const <Product>[];

    try {
      final List<Product> fresh =
          await ref.read(productRepositoryProvider).listProducts(companyId);
      // نسخة على الجهاز: من غيرها شاشة البيع بتفتح أوفلاين بكتالوج فاضي
      // ومفيش سطر يتضاف.
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      if (cache != null) {
        unawaited(
          saveCachedProducts(cache, companyId: companyId, products: fresh),
        );
      }
      return fresh;
    } on Object {
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      final List<Product>? cached =
          cache == null ? null : loadCachedProducts(cache, companyId: companyId);
      if (cached == null) rethrow;
      return cached;
    }
  }

  Future<Product> createProduct({required String name, required String defaultUnitId, required double costPrice, required double sellingPrice, String? categoryId, String? sku, String? barcode, String? description, double? minSellingPrice, double? taxRate, double? minStock, String productType = 'standard', int cartonCapacity = 0}) async {
    final String companyId = _requireCurrentCompanyId();
    final Product created = await ref.read(productRepositoryProvider).createProduct(
      companyId: companyId, name: name, defaultUnitId: defaultUnitId, costPrice: costPrice, sellingPrice: sellingPrice, categoryId: categoryId, sku: sku, barcode: barcode, description: description, minSellingPrice: minSellingPrice, taxRate: taxRate, minStock: minStock, productType: productType, cartonCapacity: cartonCapacity,
    );
    await _reload();
    ref.invalidate(productCountsProvider);
    ref.invalidate(pagedProductsProvider);
    return created;
  }

  Future<Product> updateProduct({required String productId, String? name, String? defaultUnitId, String? categoryId, bool clearCategory = false, String? sku, bool clearSku = false, String? barcode, bool clearBarcode = false, String? description, bool clearDescription = false, double? costPrice, double? sellingPrice, double? minSellingPrice, bool clearMinSellingPrice = false, double? taxRate, bool clearTaxRate = false, double? minStock, bool clearMinStock = false, bool? isActive, String? productType, int? cartonCapacity}) async {
    final Product updated = await ref.read(productRepositoryProvider).updateProduct(
      productId: productId, name: name, defaultUnitId: defaultUnitId, categoryId: categoryId, clearCategory: clearCategory, sku: sku, clearSku: clearSku, barcode: barcode, clearBarcode: clearBarcode, description: description, clearDescription: clearDescription, costPrice: costPrice, sellingPrice: sellingPrice, minSellingPrice: minSellingPrice, clearMinSellingPrice: clearMinSellingPrice, taxRate: taxRate, clearTaxRate: clearTaxRate, minStock: minStock, clearMinStock: clearMinStock, isActive: isActive, productType: productType, cartonCapacity: cartonCapacity,
    );
    await _reload();
    ref.invalidate(productCountsProvider);
    ref.invalidate(pagedProductsProvider);
    return updated;
  }

  Future<void> deleteProduct(String productId) async {
    await ref.read(productRepositoryProvider).deleteProduct(productId);
    await _reload();
    ref.invalidate(productCountsProvider);
    ref.invalidate(pagedProductsProvider);
  }

  String _requireCurrentCompanyId() {
    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null) throw const ProductException(type: ProductFailureType.unauthorized, cause: 'No company is currently selected.');
    return companyId;
  }

  Future<void> _reload() async { ref.invalidateSelf(); await future; }
}
/// الأصناف المسموحة في «الكرتونة المشكّلة» — معرّفات الأصناف بس.
///
/// قائمة فاضية معناها إن الصنف مش كرتونة بسعة/قائمة محددة، أو إن القايمة
/// لسه ما اتحمّلتش؛ الشيت بيعرض كل الأصناف في الحالة دي.
/// الأصناف المسموحة في الكرتونة: معرّف الصنف → الوحدة المختارة له.
///
/// الوحدة بتتحفظ وقت بناء الكرتونة، والكاشير بيكتب الكمية بها. الشيت
/// والفاتورة بيقروا منها، عشان الرقم على الورق يبقى له وحدة.
final FutureProviderFamily<Map<String, String>, String> productAllowedComponentsProvider =
    FutureProvider.family<Map<String, String>, String>((Ref ref, String productId) async {
  final List<Map<String, dynamic>> rows =
      await ref.read(productRepositoryProvider).listProductComponents(productId);
  return <String, String>{
    for (final Map<String, dynamic> row in rows)
      if (row['component_product_id'] is String)
        row['component_product_id'] as String:
            (row['unit_id'] as String?) ?? '',
  };
});

final AsyncNotifierProvider<ProductsNotifier, List<Product>> productsProvider = AsyncNotifierProvider<ProductsNotifier, List<Product>>(ProductsNotifier.new);

final FutureProvider<ProductCounts> productCountsProvider = FutureProvider<ProductCounts>((ref) async {
  final String? companyId = ref.watch(companyContextProvider.select((CompanyContextState s) => s.currentCompany?.id));
  if (companyId == null) return const ProductCounts.zero();
  return ref.read(productRepositoryProvider).countProducts(companyId);
});

@immutable
class ProductsFilter extends Equatable {
  const ProductsFilter({this.searchQuery = '', this.categoryId, this.isActive, this.sortField = ProductSortField.name, this.sortAscending = true});
  final String searchQuery;
  final String? categoryId;
  final bool? isActive;
  final ProductSortField sortField;
  final bool sortAscending;

  ProductsFilter copyWith({String? searchQuery, String? categoryId, bool clearCategory = false, bool? isActive, bool clearIsActive = false, ProductSortField? sortField, bool? sortAscending}) {
    return ProductsFilter(
      searchQuery: searchQuery ?? this.searchQuery,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      isActive: clearIsActive ? null : (isActive ?? this.isActive),
      sortField: sortField ?? this.sortField,
      sortAscending: sortAscending ?? this.sortAscending,
    );
  }
  @override
  List<Object?> get props => <Object?>[searchQuery, categoryId, isActive, sortField, sortAscending];
}

class ProductsFilterNotifier extends Notifier<ProductsFilter> {
  @override
  ProductsFilter build() => const ProductsFilter();
  void setSearch(String query) => state = state.copyWith(searchQuery: query);
  void setCategory(String? categoryId) => state = categoryId == null ? state.copyWith(clearCategory: true) : state.copyWith(categoryId: categoryId);
  void setStatus(bool? isActive) => state = isActive == null ? state.copyWith(clearIsActive: true) : state.copyWith(isActive: isActive);
  void setSort(ProductSortField field, {required bool ascending}) => state = state.copyWith(sortField: field, sortAscending: ascending);
  void clearAll() => state = const ProductsFilter();
}
final NotifierProvider<ProductsFilterNotifier, ProductsFilter> productsFilterProvider = NotifierProvider<ProductsFilterNotifier, ProductsFilter>(ProductsFilterNotifier.new);

@immutable
class PagedProducts extends Equatable {
  const PagedProducts({required this.items, required this.hasMore, required this.isLoadingMore});
  const PagedProducts.initial() : items = const <Product>[], hasMore = true, isLoadingMore = false;
  final List<Product> items;
  final bool hasMore;
  final bool isLoadingMore;
  PagedProducts copyWith({List<Product>? items, bool? hasMore, bool? isLoadingMore}) {
    return PagedProducts(items: items ?? this.items, hasMore: hasMore ?? this.hasMore, isLoadingMore: isLoadingMore ?? this.isLoadingMore);
  }
  @override
  List<Object?> get props => <Object?>[items, hasMore, isLoadingMore];
}

class PagedProductsNotifier extends AsyncNotifier<PagedProducts> {
  static const int _pageSize = 20;
  bool _isDisposed = false;
  int _nextOffset = 0;
  bool _isFetchingMore = false;

  @override
  Future<PagedProducts> build() async {
    _isDisposed = false;
    ref.onDispose(() => _isDisposed = true);
    final String? companyId = ref.watch(companyContextProvider.select((CompanyContextState s) => s.currentCompany?.id));
    final ProductsFilter filter = ref.watch(productsFilterProvider);
    if (companyId == null) { _nextOffset = 0; return const PagedProducts.initial(); }
    final ProductsPageResult page = await ref.read(productRepositoryProvider).listProductsPaged(
      companyId: companyId, offset: 0, limit: _pageSize, categoryId: filter.categoryId, isActive: filter.isActive, searchQuery: filter.searchQuery, sortField: filter.sortField, sortAscending: filter.sortAscending,
    );
    _nextOffset = page.items.length;
    return PagedProducts(items: page.items, hasMore: page.hasMore, isLoadingMore: false);
  }

  Future<void> loadMore() async {
    if (_isDisposed || _isFetchingMore) return;
    final PagedProducts? current = state.valueOrNull;
    if (current == null || !current.hasMore) return;
    _isFetchingMore = true;
    state = AsyncData<PagedProducts>(current.copyWith(isLoadingMore: true));
    final String? companyId = ref.read(companyContextProvider.select((CompanyContextState s) => s.currentCompany?.id));
    if (companyId == null) {
      _isFetchingMore = false;
      if (!_isDisposed) state = AsyncData<PagedProducts>(current.copyWith(isLoadingMore: false, hasMore: false));
      return;
    }
    final ProductsFilter filter = ref.read(productsFilterProvider);
    try {
      final ProductsPageResult page = await ref.read(productRepositoryProvider).listProductsPaged(
        companyId: companyId, offset: _nextOffset, limit: _pageSize, categoryId: filter.categoryId, isActive: filter.isActive, searchQuery: filter.searchQuery, sortField: filter.sortField, sortAscending: filter.sortAscending,
      );
      if (_isDisposed) return;
      _nextOffset += page.items.length;
      state = AsyncData<PagedProducts>(PagedProducts(items: <Product>[...current.items, ...page.items], hasMore: page.hasMore, isLoadingMore: false));
    } on Object catch (error, stackTrace) {
      if (_isDisposed) return;
      if (current.items.isEmpty) { state = AsyncError<PagedProducts>(error, stackTrace); } 
      else { state = AsyncData<PagedProducts>(current.copyWith(isLoadingMore: false, hasMore: false)); }
    } finally { _isFetchingMore = false; }
  }
  Future<void> refresh() async { ref.invalidateSelf(); await future; }
}
final AsyncNotifierProvider<PagedProductsNotifier, PagedProducts> pagedProductsProvider = AsyncNotifierProvider<PagedProductsNotifier, PagedProducts>(PagedProductsNotifier.new);

class ProductUnitsNotifier extends FamilyAsyncNotifier<List<ProductUnit>, String> {
  @override
  Future<List<ProductUnit>> build(String productId) async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState state) => state.currentCompany?.id,
      ),
    );

    try {
      final List<ProductUnit> fresh =
          await ref.read(productRepositoryProvider).listProductUnits(productId);
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      if (cache != null && companyId != null) {
        unawaited(saveCachedProductUnits(
          cache,
          companyId: companyId,
          productId: productId,
          units: fresh,
        ));
      }
      return fresh;
    } on Object {
      // أوفلاين: تحويلات الصنف المحفوظة — من غيرها الكرتونة بتتحسب قطعة
      // واحدة، والكمية اللي تتحجز في المخزون تبقى غلط.
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      final List<ProductUnit>? cached = cache == null || companyId == null
          ? null
          : loadCachedProductUnits(
              cache,
              companyId: companyId,
              productId: productId,
            );
      if (cached == null) rethrow;
      return cached;
    }
  }
  Future<ProductUnit> addProductUnit({
    required String unitId,
    required double conversionFactor,
    double? sellingPrice,
  }) async {
    final ProductUnit created = await ref
        .read(productRepositoryProvider)
        .addProductUnit(
          productId: arg,
          unitId: unitId,
          conversionFactor: conversionFactor,
          sellingPrice: sellingPrice,
        );
    await _reload();
    return created;
  }
  Future<ProductUnit> updateProductUnit({
    required String productUnitId,
    required double conversionFactor,
    double? sellingPrice,
    bool clearSellingPrice = false,
  }) async {
    final ProductUnit updated = await ref
        .read(productRepositoryProvider)
        .updateProductUnit(
          productUnitId: productUnitId,
          conversionFactor: conversionFactor,
          sellingPrice: sellingPrice,
          clearSellingPrice: clearSellingPrice,
        );
    await _reload();
    return updated;
  }
  Future<void> deleteProductUnit(String productUnitId) async {
    await ref.read(productRepositoryProvider).deleteProductUnit(productUnitId);
    await _reload();
  }
  Future<void> _reload() async { ref.invalidateSelf(); await future; }
}
final productUnitsProvider = AsyncNotifierProvider.family<ProductUnitsNotifier, List<ProductUnit>, String>(ProductUnitsNotifier.new);
