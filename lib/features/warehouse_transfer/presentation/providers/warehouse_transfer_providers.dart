// lib/features/warehouse_transfer/presentation/providers/warehouse_transfer_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/warehouse_transfer_repository.dart';
import '../../domain/entities/warehouse_option.dart';

final Provider<WarehouseTransferRepository> warehouseTransferRepositoryProvider =
    Provider<WarehouseTransferRepository>((ref) {
  return WarehouseTransferRepository(Supabase.instance.client);
});

/// المخازن الرئيسية للشركة.
final mainWarehousesProvider =
    FutureProvider.autoDispose.family<List<WarehouseOption>, String>(
  (ref, String companyId) async {
    return ref
        .watch(warehouseTransferRepositoryProvider)
        .listMainWarehouses(companyId);
  },
);
