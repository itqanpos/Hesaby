import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/custody_repository.dart';
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/custody_ledger_entry.dart';
import '../../domain/entities/stock_item.dart';
import '../../domain/entities/stock_request.dart';

final custodyRepositoryProvider = Provider<CustodyRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return CustodyRepository(client);
});

class CustodyRepsNotifier extends AsyncNotifier<List<CustodyRepSummary>> {
  @override
  Future<List<CustodyRepSummary>> build() async {
    final companyId = ref.watch(companyContextProvider.select((CompanyContextState s) => s.currentCompany?.id));
    if (companyId == null) return const [];
    return ref.read(custodyRepositoryProvider).listReps(companyId);
  }
  Future<void> refresh() async { ref.invalidateSelf(); await future; }
  Future<void> grantCustody(String repId) async {
    final id = _requireCompanyId();
    await ref.read(custodyRepositoryProvider).grantCustody(companyId: id, repId: repId);
    ref.invalidateSelf();
  }
  Future<void> transferCash({required String repId, required String direction, required double amount, String? notes}) async {
    final id = _requireCompanyId();
    await ref.read(custodyRepositoryProvider).transferCash(companyId: id, repId: repId, direction: direction, amount: amount, notes: notes);
    ref.invalidateSelf();
    ref.invalidate(mainTreasuryBalanceProvider);
  }
  Future<void> transferStock({required String repId, required String direction, required List<Map<String, dynamic>> items, String? notes}) async {
    final id = _requireCompanyId();
    await ref.read(custodyRepositoryProvider).transferStock(companyId: id, repId: repId, direction: direction, items: items, notes: notes);
    ref.invalidateSelf();
    // التسليم/الاسترجاع بيكتب حركة مخزون، فرصيد الفرع اللي نقطة البيع
    // والجرد بيقروا منه لازم يتحدّث كمان.
    DataInvalidation.afterStockMovementFromNotifier(ref);
  }
  Future<void> seedMainTreasury(double amount) async {
    final id = _requireCompanyId();
    await ref.read(custodyRepositoryProvider).seedMainTreasury(companyId: id, amount: amount);
    ref.invalidateSelf();
    ref.invalidate(mainTreasuryBalanceProvider);
  }
  String _requireCompanyId() {
    final id = ref.read(companyContextProvider).currentCompany?.id;
    if (id == null) throw const CustodyException(message: 'لم يتم اختيار شركة.');
    return id;
  }
}

final custodyRepsProvider = AsyncNotifierProvider<CustodyRepsNotifier, List<CustodyRepSummary>>(CustodyRepsNotifier.new);

/// أرقام شاشة «العهدة والمندوبين»: قيمة العهدة، مبيعات النهارده، التحصيل،
/// وحالة الوردية لكل مندوب — نداء واحد (`admin_rep_custody_overview`).
///
/// منفصل عن [custodyRepsProvider] عن قصد: ده النداء للمدير بس، ومسار المندوب
/// (`ownCustodyDashboardProvider`) بيفضل على `admin_list_rep_custody`.
class CustodyOverviewNotifier extends AsyncNotifier<List<CustodyRepSummary>> {
  @override
  Future<List<CustodyRepSummary>> build() async {
    final companyId = ref.watch(companyContextProvider
        .select((CompanyContextState s) => s.currentCompany?.id));
    if (companyId == null) return const [];
    return ref.read(custodyRepositoryProvider).overviewReps(companyId);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final custodyOverviewProvider =
    AsyncNotifierProvider<CustodyOverviewNotifier, List<CustodyRepSummary>>(
        CustodyOverviewNotifier.new);

/// حركة عهدة واحدة في لوحة «حركات العهدة النهارده»، مربوطة باسم المندوب.
class CustodyMovement {
  const CustodyMovement({required this.repName, required this.entry});

  final String repName;
  final CustodyLedgerEntry entry;
}

/// حركات النهارده لكل المناديب في قايمة واحدة (الأحدث الأول).
///
/// مفيش نداء مجمّع للحركات، فبنجمع كشوف المناديب المتفعّلين — نداء لكل مندوب
/// بس لليوم الحالي، وبنحدّد العدد بـ8 عشان الصفحة ماتبقاش N رحلة على الديسكتوب.
final custodyTodayMovementsProvider =
    FutureProvider.autoDispose<List<CustodyMovement>>((ref) async {
  final List<CustodyRepSummary> reps =
      await ref.watch(custodyOverviewProvider.future);
  final companyId = ref.watch(companyContextProvider
      .select((CompanyContextState s) => s.currentCompany?.id));
  if (companyId == null) return const [];

  final DateTime now = DateTime.now();
  final DateTime from = DateTime(now.year, now.month, now.day);
  final List<CustodyRepSummary> active = reps
      .where((CustodyRepSummary r) => r.isProvisioned)
      .take(8)
      .toList(growable: false);
  if (active.isEmpty) return const [];

  final CustodyRepository repo = ref.read(custodyRepositoryProvider);
  final List<List<CustodyMovement>> lists =
      await Future.wait(active.map((CustodyRepSummary r) async {
    final List<CustodyLedgerEntry> entries = await repo.getRepLedger(
      companyId: companyId,
      repId: r.salesRepId,
      from: from,
    );
    return <CustodyMovement>[
      for (final CustodyLedgerEntry e in entries)
        CustodyMovement(repName: r.fullName, entry: e),
    ];
  }));

  final List<CustodyMovement> all = <CustodyMovement>[
    for (final List<CustodyMovement> l in lists) ...l,
  ]..sort((CustodyMovement a, CustodyMovement b) =>
      b.entry.transactionDate.compareTo(a.entry.transactionDate));
  return all.take(8).toList(growable: false);
});

final custodyRepLedgerProvider = FutureProvider.autoDispose.family<List<CustodyLedgerEntry>, String>((ref, repId) async {
  final companyId = ref.watch(companyContextProvider.select((CompanyContextState s) => s.currentCompany?.id));
  if (companyId == null) return const [];
  return ref.read(custodyRepositoryProvider).getRepLedger(companyId: companyId, repId: repId);
});

/// حركات بضاعة العهدة (بالتكلفة) مع الرصيد بعد كل حركة.
final custodyRepStockLedgerProvider = FutureProvider.autoDispose
    .family<List<CustodyStockMovement>, String>((ref, repId) async {
  final companyId = ref.watch(companyContextProvider
      .select((CompanyContextState s) => s.currentCompany?.id));
  if (companyId == null) return const [];
  try {
    return await ref
        .read(custodyRepositoryProvider)
        .getRepStockLedger(companyId: companyId, repId: repId);
  } on Object {
    // الدالة لسه مش منزّلة على القاعدة: الشاشة تعرض «مفيش حركات» بدل
    // رسالة خطأ حمرا على معاينة مفيهاش المشكلة دي.
    return const <CustodyStockMovement>[];
  }
});

/// ملخص التحصيل النهارده للمندوب.
final custodyRepCollectionProvider = FutureProvider.autoDispose
    .family<CustodyCollectionSummary, String>((ref, repId) async {
  final companyId = ref.watch(companyContextProvider
      .select((CompanyContextState s) => s.currentCompany?.id));
  if (companyId == null) {
    return const CustodyCollectionSummary(
      customersCount: 0,
      collectionsTotal: 0,
    );
  }
  try {
    return await ref
        .read(custodyRepositoryProvider)
        .getCollectionSummary(companyId: companyId, repId: repId);
  } on Object {
    return const CustodyCollectionSummary(
      customersCount: 0,
      collectionsTotal: 0,
    );
  }
});

final mainTreasuryBalanceProvider = FutureProvider.autoDispose<double>((ref) async {
  final companyId = ref.watch(companyContextProvider.select((CompanyContextState s) => s.currentCompany?.id));
  // صفر هنا معناه «الخزنة فاضية»، وده مش صحيح قبل ما الشركة توصل.
  if (companyId == null) return Completer<double>().future;
  return ref.read(custodyRepositoryProvider).getMainTreasuryBalance(companyId);
});

final warehouseStockProvider = FutureProvider.autoDispose.family<List<WarehouseStockItem>, String>((ref, warehouseId) async {
  final companyId = ref.watch(companyContextProvider.select((CompanyContextState s) => s.currentCompany?.id));
  if (companyId == null) return const [];
  return ref.read(custodyRepositoryProvider).listWarehouseStock(companyId: companyId, warehouseId: warehouseId);
});

/// عدد طلبات التوريد المعلّقة، لشارة القايمة.
///
/// صفر لو القائمة مش متاحة: `admin_list_stock_requests` مرفوضة لغير
/// مالك/أدمن/مدير، والبند نفسه مش ظاهر ليهم، فمفيش داعي لنداء فاشل.
final Provider<int> pendingStockRequestsCountProvider = Provider<int>((ref) {
  final List<StockRequest> requests =
      ref.watch(allStockRequestsProvider).valueOrNull ??
          const <StockRequest>[];
  return requests.where((StockRequest r) => r.status == 'pending').length;
});

final allStockRequestsProvider = FutureProvider.autoDispose<List<StockRequest>>((ref) async {
  final companyId = ref.watch(companyContextProvider.select((CompanyContextState s) => s.currentCompany?.id));
  if (companyId == null) return const [];
  return ref.read(custodyRepositoryProvider).adminListStockRequests(companyId);
});

final ownCustodyDashboardProvider =
    FutureProvider.autoDispose<CustodyDashboard?>((ref) async {
  final companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState state) => state.currentCompany?.id,
    ),
  );
  if (companyId == null) return null;

  final String? userId = ref.watch(authProvider).session?.userId;
  if (userId == null) return null;

  final reps = await ref.read(custodyRepositoryProvider).listReps(companyId);
  for (final rep in reps) {
    if (rep.userId == userId) {
      return CustodyDashboard(
        salesRepId: rep.salesRepId,
        companyId: companyId,
        repType: rep.repType,
        treasuryId: rep.treasuryId,
        warehouseId: rep.warehouseId,
        cashBalance: rep.cashBalance,
        totalStockQty: rep.totalStockQty,
        distinctProducts: rep.distinctProducts,
        cashLastMovement: rep.cashLastMovement,
      );
    }
  }
  return null;
});

final ownCustodyLedgerProvider =
    FutureProvider.autoDispose<List<CustodyLedgerEntry>>((ref) async {
  final dashboard = await ref.watch(ownCustodyDashboardProvider.future);
  if (dashboard == null) return const [];
  return ref.read(custodyRepositoryProvider).getRepLedger(
        companyId: dashboard.companyId,
        repId: dashboard.salesRepId,
      );
});
