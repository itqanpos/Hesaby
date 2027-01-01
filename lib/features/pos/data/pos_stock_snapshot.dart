import 'dart:async';

// lib/features/pos/data/pos_stock_snapshot.dart
//
// رصيد نقطة البيع اللي على الجهاز — الأساس اللي حارس «ممنوع البيع أكتر من
// الموجود» بيشتغل عليه أوفلاين.
//
// القاعدة: كل قراءة ناجحة للرصيد بتتحفظ على الجهاز، وأي قراءة بعدها بتستخدم
// آخر نسخة لما النت يقطع. `null` معناها **الرصيد مش معروف** (الجهاز عمره ما
// شاف رصيد)، مش صفر: الفرق ده هو اللي بيمنع إننا نمنع البيع كله أول مرة
// التطبيق يفتح أوفلاين.
//
// القراءة بتفضّل مخزن نقطة البيع المختار، وترجع لرصيد الفرع لو مفيش مخزن
// (نفس ترتيب `posStockMapProvider`، من غير ما نغيّر مساره).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/json_local_cache.dart';
import '../../../core/cache/local_cache_provider.dart';
import '../../companies/presentation/providers/company_context_provider.dart';
import '../../companies/presentation/providers/company_context_state.dart';
import '../../inventory/presentation/providers/inventory_providers.dart';
import '../../warehouses/presentation/providers/pos_warehouse_provider.dart';

const String _prefix = 'pos_stock';

/// رصيد كل الأصناف في الفرع/المخزن اللي نقطة البيع شغالة عليه.
///
/// `null` = مفيش نسخة على الجهاز ومفيش اتصال.
final FutureProviderFamily<Map<String, double>?, String>
    posStockSnapshotProvider =
    FutureProvider.family<Map<String, double>?, String>((ref, branchId) async {
  // الرصيد الحيّ الأول والحفظ في الخلفية: التخزين المحلي مايعطّلش إضافة صنف
  // للسلة.
  try {
    final Map<String, double> fresh = await _fetchPosStock(ref, branchId);
    final JsonLocalCache? cache = ref.read(jsonLocalCacheProvider).valueOrNull;
    if (cache != null) {
      unawaited(cache.saveList(
        prefix: _prefix,
        companyId: branchId,
        items: <Map<String, Object?>>[
          for (final MapEntry<String, double> entry in fresh.entries)
            <String, Object?>{
              'product_id': entry.key,
              'quantity': entry.value,
            },
        ],
      ));
    }
    return fresh;
  } on Object {
    JsonLocalCache? cache;
    try {
      cache = await ref
          .read(jsonLocalCacheProvider.future)
          .timeout(const Duration(seconds: 1));
    } on Object {
      cache = null;
    }
    final List<Map<String, dynamic>>? rows =
        cache?.loadList(prefix: _prefix, companyId: branchId);
    if (rows == null) return null;
    return <String, double>{
      for (final Map<String, dynamic> row in rows)
        if (row['product_id'] is String)
          row['product_id'] as String:
              (row['quantity'] as num?)?.toDouble() ?? 0,
    };
  }
});

Future<Map<String, double>> _fetchPosStock(Ref ref, String branchId) async {
  final String? companyId = ref.read(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );

  if (companyId != null) {
    final PosWarehouseState? warehouseState = await ref.read(
      posWarehouseProvider(
        PosWarehouseScope(companyId: companyId, branchId: branchId),
      ).future,
    );
    final String? warehouseId = warehouseState?.selected?.id;

    if (warehouseId != null) {
      final Map<String, double>? warehouseStock =
          await ref.read(warehouseStockProvider(warehouseId).future);
      if (warehouseStock != null) return warehouseStock;
    }
  }

  final List<dynamic> balances =
      await ref.read(inventoryBalancesProvider(branchId).future);
  return <String, double>{
    for (final dynamic b in balances)
      if (b.productId is String && b.quantityOnHand is num)
        b.productId as String: (b.quantityOnHand as num).toDouble(),
  };
}
