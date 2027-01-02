// lib/features/warehouses/presentation/providers/pos_warehouse_provider.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/cache/json_local_cache.dart';
import '../../../../core/cache/local_cache_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../inventory/presentation/providers/inventory_providers.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../data/pos_warehouse_repository.dart';

final Provider<PosWarehouseRepository> posWarehouseRepositoryProvider =
    Provider<PosWarehouseRepository>((ref) {
  return PosWarehouseRepository(Supabase.instance.client);
});

/// الفرع اللي بنسأل عن مخزنه.
@immutable
class PosWarehouseScope extends Equatable {
  const PosWarehouseScope({required this.companyId, required this.branchId});

  final String companyId;
  final String branchId;

  @override
  List<Object?> get props => <Object?>[companyId, branchId];
}

/// المخازن المتاحة للفرع والمخزن المختار.
@immutable
class PosWarehouseState extends Equatable {
  const PosWarehouseState({
    this.warehouses = const <WarehouseOption>[],
    this.selected,
  });

  final List<WarehouseOption> warehouses;
  final WarehouseOption? selected;

  /// فرع بمخزن رئيسي واحد مش محتاج شريط اختيار خالص.
  bool get showSelector => warehouses.length > 1;

  PosWarehouseState copyWith({
    List<WarehouseOption>? warehouses,
    WarehouseOption? selected,
    bool clearSelected = false,
  }) {
    return PosWarehouseState(
      warehouses: warehouses ?? this.warehouses,
      selected: clearSelected ? null : (selected ?? this.selected),
    );
  }

  @override
  List<Object?> get props => <Object?>[warehouses, selected];
}

/// مخزن نقطة البيع الحالي.
///
/// القاعدة: المخزن المختار آخر مرة على الجهاز لو لسه موجود، وإلا المخزن
/// الافتراضي للفرع، وإلا الأقدم. الاختيار بيفضل لحد ما الكاشير يغيّره،
/// ومش بيتأثر بتغيير الوردية.
class PosWarehouseController
    extends FamilyAsyncNotifier<PosWarehouseState, PosWarehouseScope> {
  static const String _prefsPrefix = 'pos_warehouse_';

  PosWarehouseScope? _scope;

  String _key(PosWarehouseScope scope) =>
      '$_prefsPrefix${scope.companyId}_${scope.branchId}';

  @override
  Future<PosWarehouseState> build(PosWarehouseScope arg) async {
    _scope = arg;

    final List<WarehouseOption> warehouses = await ref
        .read(posWarehouseRepositoryProvider)
        .listBranchWarehouses(
          companyId: arg.companyId,
          branchId: arg.branchId,
        );

    if (warehouses.isEmpty) {
      return const PosWarehouseState();
    }

    String? saved;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      saved = prefs.getString(_key(arg));
    } on Object catch (error, stackTrace) {
      AppLogger.warning('تعذّر قراءة المخزن المحفوظ: $error');
      AppLogger.error('prefs', error, stackTrace);
    }

    final WarehouseOption selected = warehouses.firstWhere(
      (WarehouseOption w) => w.id == saved,
      orElse: () => warehouses.firstWhere(
        (WarehouseOption w) => w.isDefault,
        orElse: () => warehouses.first,
      ),
    );

    return PosWarehouseState(warehouses: warehouses, selected: selected);
  }

  /// يغيّر مخزن الشاشة ويثبّته على الجهاز.
  Future<void> select(WarehouseOption warehouse) async {
    final PosWarehouseScope? scope = _scope;
    final PosWarehouseState? current = state.valueOrNull;
    if (scope == null || current == null) return;
    if (current.selected?.id == warehouse.id) return;

    state = AsyncData<PosWarehouseState>(
      current.copyWith(selected: warehouse),
    );

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(scope), warehouse.id);
    } on Object catch (error, stackTrace) {
      AppLogger.error('تعذّر حفظ المخزن المختار', error, stackTrace);
    }
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final posWarehouseProvider = AsyncNotifierProvider.family<PosWarehouseController,
    PosWarehouseState, PosWarehouseScope>(PosWarehouseController.new);

/// رصيد المخزن لكل صنف. `null` يعني الجدول لسه مش موجود — الشاشة ترجع
/// لرصيد الفرع بدل ما تعرض صفر.
final warehouseStockProvider =
    FutureProvider.autoDispose.family<Map<String, double>?, String>(
  (ref, String warehouseId) {
    if (warehouseId.isEmpty) return Future<Map<String, double>?>.value(null);
    return ref.read(posWarehouseRepositoryProvider).stockMap(warehouseId);
  },
);

/// مخزون كل منتجات **المخزن اللي نقطة البيع شغالة عليه** (مفتاح = productId).
///
/// البادج على كارت الصنف بيقرا من هنا. قبل كده كان بيقرا `inventory_balances`
/// للفرع، فالرقم كان مجموع المخازن الرئيسية — كاشير يشوف ٢٦٩٧٠ ومش قادر
/// يبيع غير اللي في مخزنه. دلوقتي:
///   * `ref.watch` على المخزن المختار، فالبادج بيتحدّث لحظة ما الكاشير يغيّر
///     المخزن؛
///   * الكمية من `warehouse_balances` بتاع المخزن ده (view على دفتر الحركات)؛
///   * لو الـview لسه مش موجودة (قاعدة قديمة) بنرجع لرصيد
///     الفرع عشان الشاشة ما تفضاش.
///
/// **`watch` مش `read`** (باج طارق على 804): الخريطة دي كانت بتقرا
/// `inventoryBalancesProvider` بـ`read`، فمفيش أي ارتباط بينهم — الفاتورة
/// بتلغي الـprovider صح لكن الخريطة بتفضل مخزّنة نسختها القديمة، والبادج
/// يفضل برقم قديم لحد reload كامل. بـ`watch` الخريطة بقت مشتقة، فأي إبطال
/// للمخزون بيعيد حسابها والبادج يتحدث فورًا.
/// تكلفة الوحدة لكل صنف في الفرع — نفس مصدر الربح في التطبيق:
/// `inventory_balances.average_cost` (اللي الباك-إند بيستخدمه في
/// `sale_items.unit_cost`، ميجريشن 202612120023/24).
///
/// نقطة البيع بتستخدمها كأرضية سعر: صنف ملوش `min_price` مايتبيعش بأقل من
/// تكلفته (قرار محمد 19 ديسمبر). الأصناف اللي تكلفتها صفر بتتشال من الخريطة،
/// فمفيش أرضية تكلفة وهمية.
final posCostMapProvider =
    FutureProvider.family<Map<String, double>, String>((ref, branchId) async {
  final List<dynamic> balances =
      await ref.watch(inventoryBalancesProvider(branchId).future);
  return <String, double>{
    for (final dynamic b in balances)
      if (b.productId is String &&
          b.averageCost is num &&
          (b.averageCost as num) > 0)
        b.productId as String: (b.averageCost as num).toDouble(),
  };
});

/// رصيد المخزن اللي نقطة البيع شغالة عليه، بقراءة من الجهاز لما النت يقطع.
///
/// **الفخ اللي كان بيوقف البيع أوفلاين:** الفشل كان بيرجّع خريطة فاضية `{}`،
/// والخريطة الفاضية معناها لكل صنف «رصيده صفر» — فالكاشير يشوف «لا يوجد
/// مخزون» على كل حاجة، ويفتح الصنف فيرفض الإضافة. «مش عارف» مش «صفر».
///
/// دلوقتي: قراءة ناجحة بتتحفظ، وفشل بيرجّع آخر نسخة محفوظة. لو مفيش نسخة
/// خالص بترجع `{}` زي الأول (واللي بيستهلكها لازم يفرّق: شوف
/// `posStockSnapshotProvider` اللي بيرجّع `null` لـ«مش معروف»).
final posStockMapProvider = FutureProvider.family<Map<String, double>, String>(
  (ref, branchId) async {
    try {
      final String? companyId = ref.watch(
        companyContextProvider.select(
          (CompanyContextState s) => s.currentCompany?.id,
        ),
      );

      if (companyId != null) {
        final PosWarehouseState? warehouseState = await ref.watch(
          posWarehouseProvider(
            PosWarehouseScope(companyId: companyId, branchId: branchId),
          ).future,
        );
        final String? warehouseId = warehouseState?.selected?.id;

        if (warehouseId != null) {
          final Map<String, double>? warehouseStock =
              await ref.watch(warehouseStockProvider(warehouseId).future);
          if (warehouseStock != null) {
            return warehouseStock;
          }
        }
      }

      final List<dynamic> balances =
          await ref.watch(inventoryBalancesProvider(branchId).future);
      final Map<String, double> fresh = <String, double>{
        for (final dynamic b in balances)
          if (b.productId is String && b.quantityOnHand is num)
            b.productId as String: (b.quantityOnHand as num).toDouble(),
      };
      unawaited(_saveStockMap(ref, branchId, fresh));
      return fresh;
    } on Object {
      // أوفلاين: آخر رصيد معروف لنفس الفرع. مفيش نسخة = خريطة فاضية زي
      // الأول (الشاشة بتعرض الشارة من غير رقم، ومش بتمنع).
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      final List<Map<String, dynamic>>? rows =
          cache?.loadList(prefix: _stockMapPrefix, companyId: branchId);
      if (rows == null) return <String, double>{};
      return <String, double>{
        for (final Map<String, dynamic> row in rows)
          if (row['product_id'] is String)
            row['product_id'] as String:
                (row['quantity'] as num?)?.toDouble() ?? 0,
      };
    }
  },
);

const String _stockMapPrefix = 'pos_stock';

Future<void> _saveStockMap(
  Ref ref,
  String branchId,
  Map<String, double> stock,
) async {
  final JsonLocalCache? cache = ref.read(jsonLocalCacheProvider).valueOrNull;
  if (cache == null) return;
  await cache.saveList(
    prefix: _stockMapPrefix,
    companyId: branchId,
    items: <Map<String, Object?>>[
      for (final MapEntry<String, double> entry in stock.entries)
        <String, Object?>{'product_id': entry.key, 'quantity': entry.value},
    ],
  );
}

