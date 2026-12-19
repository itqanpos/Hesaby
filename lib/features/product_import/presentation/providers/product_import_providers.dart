// lib/features/product_import/presentation/providers/product_import_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../inventory/presentation/providers/inventory_providers.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../../warehouses/presentation/providers/warehouse_providers.dart';
import '../../data/product_import_executor.dart';
import '../../data/services/table_file_reader.dart';

/// منتقي الملفات. الاختبارات بتبدّله بمنتقي وهمي.
final Provider<ImportFilePicker> importFilePickerProvider =
    Provider<ImportFilePicker>((Ref ref) => const DeviceImportFilePicker());

final Provider<TableFileReader> tableFileReaderProvider =
    Provider<TableFileReader>((Ref ref) => const TableFileReader());

final Provider<ProductImportExecutor> productImportExecutorProvider =
    Provider<ProductImportExecutor>((Ref ref) {
  return SupabaseProductImportExecutor(
    products: ref.watch(productRepositoryProvider),
    units: ref.watch(unitRepositoryProvider),
    inventory: ref.watch(inventoryRepositoryProvider),
  );
});

/// أصناف الشركة الحالية — بتتقارن بيها صفوف الملف عشان نعرف الموجود.
final importExistingProductsProvider =
    FutureProvider.autoDispose.family<List<Product>, String>(
  (Ref ref, String companyId) async {
    if (companyId.isEmpty) return const <Product>[];
    return ref.watch(productRepositoryProvider).listProducts(companyId);
  },
);

/// وحدات الشركة الحالية.
final importUnitsProvider =
    FutureProvider.autoDispose.family<List<Unit>, String>(
  (Ref ref, String companyId) async {
    if (companyId.isEmpty) return const <Unit>[];
    return ref.watch(unitRepositoryProvider).listUnits(companyId);
  },
);

/// مخازن الشركة. الاستيراد بيكتب في مخزن رئيسي المستخدم بيختاره.
final importWarehousesProvider =
    FutureProvider.autoDispose.family<List<WarehouseOption>, String>(
  (Ref ref, String companyId) async {
    if (companyId.isEmpty) return const <WarehouseOption>[];
    return ref.watch(companyWarehousesProvider(companyId).future);
  },
);
