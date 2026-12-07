// lib/features/warehouses/presentation/providers/warehouse_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/warehouse_admin_repository.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';

final Provider<WarehouseAdminRepository> warehouseAdminRepositoryProvider =
    Provider<WarehouseAdminRepository>((ref) {
  return WarehouseAdminRepository(Supabase.instance.client);
});

/// كل مخازن الشركة — الرئيسية وعهد المناديب.
final companyWarehousesProvider =
    FutureProvider.autoDispose.family<List<WarehouseOption>, String>(
  (ref, String companyId) async {
    return ref.watch(warehouseAdminRepositoryProvider).listWarehouses(companyId);
  },
);
