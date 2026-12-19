// lib/features/product_import/presentation/providers/product_import_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../../inventory/presentation/providers/inventory_providers.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../../warehouses/presentation/providers/warehouse_providers.dart';
import '../../data/product_import_executor.dart';
import '../../data/services/supabase_import_match_source.dart';
import '../../data/services/table_file_reader.dart';
import '../../domain/services/import_match_source.dart';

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

/// مطابقة الأصناف الموجودة: بتسأل عن مفاتيح الملف بس، مش كتالوج الشركة.
final Provider<ImportMatchSource> importMatchSourceProvider =
    Provider<ImportMatchSource>((Ref ref) {
  return const SupabaseImportMatchSource();
});

/// وحدات الشركة الحالية.
final importUnitsProvider =
    FutureProvider.autoDispose.family<List<Unit>, String>(
  (Ref ref, String companyId) async {
    if (companyId.isEmpty) return const <Unit>[];
    return ref.watch(unitRepositoryProvider).listUnits(companyId);
  },
);

/// سقف باقة الشركة للأصناف + المستخدم منها دلوقتي.
///
/// الفحص بيتعمل على السيرفر بنفس الدالتين اللي التريجر بيستخدمهم، عشان
/// المعاينة تقول «هتعدي السقف» قبل ما 100 صف يفشلوا واحد واحد. لو الدالتين
/// مش متاحتين للعميل، بيرجع `null` وساعتها الرفض وقت التنفيذ لسه بيقول
/// السبب بالرسالة العربية اللي جاية من السيرفر.
typedef PlanLimitSnapshot = ({int? limit, int usage});

final importPlanLimitProvider =
    FutureProvider.autoDispose.family<PlanLimitSnapshot?, String>(
  (Ref ref, String companyId) async {
    if (companyId.isEmpty) return null;
    final SupabaseClient? client = ref.watch(supabaseClientProvider);
    if (client == null) return null;
    try {
      final Object? limit = await client.rpc(
        'company_plan_limit',
        params: <String, dynamic>{'p_company_id': companyId, 'p_kind': 'products'},
      );
      final Object? usage = await client.rpc(
        'company_usage',
        params: <String, dynamic>{'p_company_id': companyId, 'p_kind': 'products'},
      );
      return (
        limit: limit is int ? limit : int.tryParse('$limit'),
        usage: usage is int ? usage : int.tryParse('$usage') ?? 0,
      );
    } catch (_) {
      return null;
    }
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
