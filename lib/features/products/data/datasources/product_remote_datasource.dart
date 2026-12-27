// lib/features/products/data/datasources/product_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../domain/repositories/product_repository.dart';
import '../models/product_model.dart';
import '../models/product_unit_model.dart';

/// Thin wrapper around the Supabase queries for `products` and
/// `product_units`.
///
/// This is the only file within the products feature that talks to Supabase
/// directly for products and their unit conversions. Everything above this
/// class deals with [ProductModel] / [ProductUnitModel] and never sees
/// Supabase types.
///
/// Tenant isolation is enforced by Row Level Security and by composite
/// foreign keys:
/// * `products` rows are visible / writable only for companies where the
///   current user has an active membership (RLS).
/// * `products.category_id` / `products.default_unit_id` can only reference
///   a category / unit of the same company (composite FKs).
/// * `product_units` rows are similarly scoped by RLS and by composite FKs
///   on both the product and the unit.
///
/// The data source never accepts a `userId` and never trusts a
/// client-supplied identity. The active identity is always `auth.uid()`,
/// evaluated inside the database.
class ProductRemoteDataSource {
  const ProductRemoteDataSource(this._client);

  /// Active Supabase client, or `null` when Supabase was not initialised.
  final SupabaseClient? _client;

  /// Whether this data source can perform remote queries.
  bool get isAvailable => _client != null;

  // ---------------------------------------------------------------------------
  // Products — legacy (unpaged)
  // ---------------------------------------------------------------------------

  /// Returns products of [companyId] visible to the current user.
  ///
  /// Inactive products are omitted unless [includeInactive] is `true`. When
  /// [categoryId] is provided, only products of that category are returned.
  /// Results are ordered by name.
  ///
  /// Kept for consumers that genuinely need every product in memory (POS
  /// scanner fallback, sale form lookup). New UI should prefer
  /// [listProductsPaged].
  Future<List<ProductModel>> listProducts(
    String companyId, {
    required bool includeInactive,
    String? categoryId,
  }) async {
    final SupabaseClient client = _requireClient();

    // `var` infers `PostgrestFilterBuilder<PostgrestList>`. Reassignment is
    // used because filters must be applied conditionally; Dart preserves the
    // concrete type across reassignments of the same builder.
    var query = client.from('products').select().eq('company_id', companyId);

    if (!includeInactive) {
      query = query.eq('is_active', true);
    }
    if (categoryId != null) {
      query = query.eq('category_id', categoryId);
    }

    // PostgREST caps a single response (1000 rows on this project), so a
    // catalogue bigger than that was silently truncated and every product
    // after the first page never reached the app. Page until a short page.
    const int pageSize = 1000;
    final ordered =
        query.order('name', ascending: true).order('id', ascending: true);
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    int offset = 0;
    while (true) {
      final List<Map<String, dynamic>> page =
          await ordered.range(offset, offset + pageSize - 1);
      rows.addAll(page);
      if (page.length < pageSize) break;
      offset += pageSize;
    }

    return rows.map(ProductModel.fromMap).toList(growable: false);
  }

  /// Returns the product with [productId], or throws if inaccessible.
  Future<ProductModel> getProduct(String productId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('products')
        .select()
        .eq('id', productId)
        .single();

    return ProductModel.fromMap(row);
  }

  // ---------------------------------------------------------------------------
  // Products — paginated / filtered / sorted
  // ---------------------------------------------------------------------------

  /// Fetches one page of products with optional filter, search and sort.
  ///
  /// - [categoryId] filters by category.
  /// - [isActive] filters by active flag; `null` means "both".
  /// - [searchQuery] matches name / SKU / barcode (case-insensitive
  ///   substring), with PostgREST special characters neutralised.
  /// - [sortColumn] and [sortAscending] control the ORDER BY clause.
  ///
  /// A tie-breaker on `id` is always appended so the pagination window
  /// stays stable across requests.
  Future<List<ProductModel>> listProductsPaged({
    required String companyId,
    required int offset,
    required int limit,
    String? categoryId,
    bool? isActive,
    String? searchQuery,
    required String sortColumn,
    required bool sortAscending,
  }) async {
    final SupabaseClient client = _requireClient();

    // Build the filter chain with a `PostgrestFilterBuilder` variable.
    // `.order()` and `.range()` return different builder types, so they
    // are applied in a single trailing chain instead of being reassigned.
    var filterBuilder =
        client.from('products').select().eq('company_id', companyId);

    if (isActive != null) {
      filterBuilder = filterBuilder.eq('is_active', isActive);
    }
    if (categoryId != null) {
      filterBuilder = filterBuilder.eq('category_id', categoryId);
    }

    final String? rawSearch = searchQuery?.trim();
    if (rawSearch != null && rawSearch.isNotEmpty) {
      final String term = _sanitizeSearchTerm(rawSearch);
      if (term.isNotEmpty) {
        filterBuilder = filterBuilder.or(
          'name.ilike.%$term%,sku.ilike.%$term%,barcode.ilike.%$term%',
        );
      }
    }

    final List<Map<String, dynamic>> rows = await filterBuilder
        .order(sortColumn, ascending: sortAscending)
        .order('id', ascending: true)
        .range(offset, offset + limit - 1);

    return rows.map(ProductModel.fromMap).toList(growable: false);
  }

  /// Counts products of [companyId], optionally filtered by active flag.
  ///
  /// Implemented by fetching only the `id` column and counting rows in
  /// Dart. This avoids a dependency on the PostgREST count header, which
  /// is not exposed uniformly by the Supabase Dart client across versions.
  /// The payload for 1,000–10,000 rows stays small (36–360 KB).
  Future<int> countProducts(
    String companyId, {
    bool? isActive,
  }) async {
    final SupabaseClient client = _requireClient();

    var query =
        client.from('products').select('id').eq('company_id', companyId);

    if (isActive != null) {
      query = query.eq('is_active', isActive);
    }

    final List<Map<String, dynamic>> rows = await query;

    return rows.length;
  }

  /// Neutralises PostgREST-special characters in a user-supplied search
  /// term before it is embedded in an `.or(...)` filter.
  ///
  /// PostgREST treats commas as filter separators and `%` / `_` as LIKE
  /// wildcards. Rather than attempt to escape them (the escaping rules
  /// differ between PostgREST versions), they are replaced with a single
  /// space and the result is trimmed. Users can still search for any
  /// ordinary word, number or hyphenated code.
  static String _sanitizeSearchTerm(String input) {
    final String cleaned =
        input.replaceAll(RegExp(r'[%,_\\]'), ' ').trim();
    return cleaned;
  }

  // ---------------------------------------------------------------------------
  // Products — mutations
  // ---------------------------------------------------------------------------

  /// Inserts a new product and returns the created row.
  Future<ProductModel> createProduct({
    required String companyId,
    required String name,
    required String defaultUnitId,
    required double costPrice,
    required double sellingPrice,
    String? categoryId,
    String? sku,
    String? barcode,
    String? description,
    double? minSellingPrice,
    double? taxRate,
    double? minStock,
    String productType = 'standard',
    int cartonCapacity = 0,
  }) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> payload = <String, dynamic>{
      'company_id': companyId,
      'name': name.trim(),
      'default_unit_id': defaultUnitId,
      'cost_price': costPrice,
      'selling_price': sellingPrice,
      if (categoryId != null) 'category_id': categoryId,
      if (sku != null && sku.trim().isNotEmpty) 'sku': sku.trim(),
      if (barcode != null && barcode.trim().isNotEmpty)
        'barcode': barcode.trim(),
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
      if (minSellingPrice != null) 'min_selling_price': minSellingPrice,
      if (taxRate != null) 'tax_rate': taxRate,
      if (minStock != null) 'min_stock': minStock,
      'product_type': productType,
      'carton_capacity': cartonCapacity,
    };

    final Map<String, dynamic> row = await client
        .from('products')
        .insert(payload)
        .select()
        .single();

    return ProductModel.fromMap(row);
  }

  /// Updates an existing product and returns the updated row.
  ///
  /// Only non-null fields are sent, except for the six nullable columns that
  /// carry an explicit `clear*` flag to disambiguate "leave as is" from
  /// "set to null".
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
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> payload = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (defaultUnitId != null) 'default_unit_id': defaultUnitId,
      if (clearCategory) 'category_id': null,
      if (!clearCategory && categoryId != null) 'category_id': categoryId,
      if (clearSku) 'sku': null,
      if (!clearSku && sku != null) 'sku': sku.trim(),
      if (clearBarcode) 'barcode': null,
      if (!clearBarcode && barcode != null) 'barcode': barcode.trim(),
      if (clearDescription) 'description': null,
      if (!clearDescription && description != null)
        'description': description.trim(),
      if (costPrice != null) 'cost_price': costPrice,
      if (sellingPrice != null) 'selling_price': sellingPrice,
      if (clearMinSellingPrice) 'min_selling_price': null,
      if (!clearMinSellingPrice && minSellingPrice != null)
        'min_selling_price': minSellingPrice,
      if (clearTaxRate) 'tax_rate': null,
      if (!clearTaxRate && taxRate != null) 'tax_rate': taxRate,
      if (clearMinStock) 'min_stock': null,
      if (!clearMinStock && minStock != null) 'min_stock': minStock,
      if (isActive != null) 'is_active': isActive,
      if (productType != null) 'product_type': productType,
      if (cartonCapacity != null) 'carton_capacity': cartonCapacity,
    };

    final Map<String, dynamic> row = await client
        .from('products')
        .update(payload)
        .eq('id', productId)
        .select()
        .single();

    return ProductModel.fromMap(row);
  }

  /// Deletes the product with [productId].
  Future<void> deleteProduct(String productId) async {
    final SupabaseClient client = _requireClient();

    await client.from('products').delete().eq('id', productId);
  }

  // ---------------------------------------------------------------------------
  // Product units (non-base conversions)
  // ---------------------------------------------------------------------------

  /// Returns every non-base unit conversion of [productId], oldest first.
  Future<List<ProductUnitModel>> listProductUnits(String productId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('product_units')
        .select()
        .eq('product_id', productId)
        .order('created_at', ascending: true);

    return rows.map(ProductUnitModel.fromMap).toList(growable: false);
  }

  /// Inserts a new non-base unit conversion for [productId].
  ///
  /// `company_id` is required by the database but is not part of the Domain
  /// interface. It is derived here by reading the product's `company_id`
  /// first. This keeps the repository interface free of a value that is
  /// always implied by the product, and it preserves tenant integrity: the
  /// subsequent composite FKs on `product_units` guarantee that the unit
  /// belongs to the same company as the product.
  Future<ProductUnitModel> addProductUnit({
    required String productId,
    required String unitId,
    required double conversionFactor,
    double? sellingPrice,
  }) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> productRow = await client
        .from('products')
        .select('company_id')
        .eq('id', productId)
        .single();

    final Object? rawCompanyId = productRow['company_id'];
    if (rawCompanyId is! String || rawCompanyId.isEmpty) {
      throw const ProductException(
        type: ProductFailureType.invalidResponse,
        cause: 'Product row is missing a valid company_id.',
      );
    }

    final Map<String, dynamic> payload = <String, dynamic>{
      'company_id': rawCompanyId,
      'product_id': productId,
      'unit_id': unitId,
      'conversion_factor': conversionFactor,
    };
    if (sellingPrice != null) {
      payload['selling_price'] = sellingPrice;
    }

    final Map<String, dynamic> row = await client
        .from('product_units')
        .insert(payload)
        .select()
        .single();

    return ProductUnitModel.fromMap(row);
  }

  /// Updates the conversion factor of an existing product-unit row.
  /// Updates the conversion factor (and optionally the price) of an existing
  /// product-unit row.
  ///
  /// [sellingPrice] is written only when given, and [clearSellingPrice]
  /// removes an explicit price so the row falls back to
  /// `product.sellingPrice * conversionFactor`. Passing neither leaves the
  /// stored price untouched, which is what a factor-only edit expects.
  Future<ProductUnitModel> updateProductUnit({
    required String productUnitId,
    required double conversionFactor,
    double? sellingPrice,
    bool clearSellingPrice = false,
  }) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> changes = <String, dynamic>{
      'conversion_factor': conversionFactor,
    };
    if (sellingPrice != null) {
      changes['selling_price'] = sellingPrice;
    } else if (clearSellingPrice) {
      changes['selling_price'] = null;
    }

    final Map<String, dynamic> row = await client
        .from('product_units')
        .update(changes)
        .eq('id', productUnitId)
        .select()
        .single();

    return ProductUnitModel.fromMap(row);
  }

  /// Deletes a non-base unit conversion.
  Future<void> deleteProductUnit(String productUnitId) async {
    final SupabaseClient client = _requireClient();

    await client.from('product_units').delete().eq('id', productUnitId);
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const ProductException(
        type: ProductFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }
    return client;
  }

  static const String _supabaseUnavailableMessage =
      'Supabase client is not initialised.';

  /// الأصناف المسموحة في «الكرتونة المشكّلة» (`product_components`).
  ///
  /// بترجع معرّفات الأصناف ووحداتها بس: الشاشة عندها قايمة الأصناف كاملة،
  /// فمحتاجة تعرف مين مسموح.
  Future<List<Map<String, dynamic>>> listProductComponents(
    String productId,
  ) async {
    final SupabaseClient client = _requireClient();
    final List<Map<String, dynamic>> rows = await client
        .from('product_components')
        .select('component_product_id, unit_id, quantity')
        .eq('product_id', productId);
    return rows;
  }

  /// بتستبدل قائمة الأصناف المسموحة كلها — الحذف والإضافة في نداء واحد.
  Future<void> replaceProductComponents({
    required String companyId,
    required String productId,
    required List<Map<String, dynamic>> rows,
  }) async {
    final SupabaseClient client = _requireClient();
    await client
        .from('product_components')
        .delete()
        .eq('product_id', productId)
        .eq('company_id', companyId);

    if (rows.isEmpty) return;

    await client.from('product_components').insert(<Map<String, dynamic>>[
      for (final Map<String, dynamic> row in rows)
        <String, dynamic>{
          'company_id': companyId,
          'product_id': productId,
          'component_product_id': row['component_product_id'],
          'unit_id': row['unit_id'],
          'quantity': row['quantity'] ?? 1,
        },
    ]);
  }
}
