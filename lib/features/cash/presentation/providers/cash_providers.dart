// lib/features/cash/presentation/providers/cash_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/operation_trigger.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/members_providers.dart';
// ✅ تم حذف استيراد company_context_state.dart
import '../../data/datasources/cash_remote_datasource.dart';
import '../../data/repositories/cash_repository_impl.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/shift_totals.dart';
import '../../domain/entities/cash_report_entities.dart';
import '../../domain/repositories/cash_repository.dart';

final Provider<CashRepository> cashRepositoryProvider = Provider<CashRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return CashRepositoryImpl(CashRemoteDataSource(client));
});

class CashOverviewNotifier extends AsyncNotifier<CashOverview> {
  @override
  Future<CashOverview> build() async {
    final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
    if (companyId == null) return const CashOverview.empty();

    final CashOverview overview =
        await ref.read(cashRepositoryProvider).getOverview(companyId);

    // الافتتاحي إقرار بالنقدية الموجودة في الدرج، مش إيداع (حكم المحاسب).
    // رصيد حساب الخزنة = حركات حقيقية بس، وهو نفسه اللي الكاشير بيعدّه،
    // فإضافة الافتتاحي هنا كانت بتضاعف الرقم طول ما الوردية مفتوحة
    // (577 → 1,134 بعد صادر 20).
    return overview;
  }
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}
final cashOverviewProvider = AsyncNotifierProvider<CashOverviewNotifier, CashOverview>(CashOverviewNotifier.new);

/// وارد/صادر اليوم من الداتابيز.
///
/// كان بيتحسب من `cashTransactionsProvider` اللي بيحمّل **آخر 200 حركة** بس،
/// فأي شركة عندها أكتر من كده كانت بتقرأ «وارد اليوم / صادر اليوم / صافي
/// اليوم» ناقصة من غير ما حد ياخد باله. الرصيد نفسه بيتحسب من كل الحركات،
/// فالكارت والمؤشرات كانوا بيتكلموا عن مجموعتين مختلفتين.
final cashDayTotalsProvider = FutureProvider<CashFlowSummary>((Ref ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select((s) => s.currentCompany?.id),
  );
  if (companyId == null) return const CashFlowSummary.empty();
  final DateTime now = DateTime.now();
  return ref.read(cashRepositoryProvider).cashReportTotals(
        companyId: companyId,
        fromDate: DateTime(now.year, now.month, now.day),
        toDate: DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
      );
});

class CashTransactionsNotifier extends AsyncNotifier<List<CashTransaction>> {
  @override
  Future<List<CashTransaction>> build() async {
    final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
    if (companyId == null) return const <CashTransaction>[];
    return ref.read(cashRepositoryProvider).listTransactions(companyId: companyId, limit: 200);
  }
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
  Future<void> addManual({required String accountId, String? branchId, String? categoryId, required CashDirection direction, required double amount, String? reference, String? notes, DateTime? transactionDate}) async {
    final companyId = _requireCompanyId();
    await ref.read(cashRepositoryProvider).recordManualTransaction(companyId: companyId, accountId: accountId, branchId: branchId, categoryId: categoryId, direction: direction, amount: amount, reference: reference, notes: notes, transactionDate: transactionDate);
    // الحركة بتحرّك الخزنة **وتقرير الخزنة** وحركات الوردية المفتوحة.
    DataInvalidation.afterCashMovementFromNotifier(ref);
    await refresh();
  }
  String _requireCompanyId() {
    final id = ref.read(companyContextProvider).currentCompany?.id;
    if (id == null) throw const CashException(type: CashFailureType.unauthorized, cause: 'No company selected.');
    return id;
  }
}
final cashTransactionsProvider = AsyncNotifierProvider<CashTransactionsNotifier, List<CashTransaction>>(CashTransactionsNotifier.new);

class CashAccountsNotifier extends AsyncNotifier<List<CashAccount>> {
  @override
  Future<List<CashAccount>> build() async {
    final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
    if (companyId == null) return const <CashAccount>[];
    return ref.read(cashRepositoryProvider).listAccounts(companyId);
  }
  Future<CashAccount> create({required String name, required CashAccountType type}) async {
    final companyId = ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) throw const CashException(type: CashFailureType.unauthorized, cause: 'No company');
    final created = await ref.read(cashRepositoryProvider).createAccount(companyId: companyId, name: name, type: type);
    ref.invalidateSelf();
    ref.invalidate(cashOverviewProvider);
    await future;
    return created;
  }
}
/// أرصدة الخزائن (`treasuries`) — خزنة الفرع وعهد المندوبين.
///
/// الشاشة كانت بتعرض «حسابات» نقدية بدل الخزائن، فعهدة المندوب مكانت
/// موجودة أصلًا. الرصيد هنا محسوب من حركات حساب كل خزنة (وارد − منصرف).
final FutureProvider<List<TreasuryBalance>> treasuryBalancesProvider =
    FutureProvider<List<TreasuryBalance>>((Ref ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select((s) => s.currentCompany?.id),
  );
  if (companyId == null) return const <TreasuryBalance>[];
  return ref.read(cashRepositoryProvider).getTreasuryBalances(companyId);
});

final cashAccountsProvider = AsyncNotifierProvider<CashAccountsNotifier, List<CashAccount>>(CashAccountsNotifier.new);

class CashCategoriesNotifier extends AsyncNotifier<List<CashCategory>> {
  @override
  Future<List<CashCategory>> build() async {
    final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
    if (companyId == null) return const <CashCategory>[];
    return ref.read(cashRepositoryProvider).listCategories(companyId);
  }
  Future<CashCategory> create({required String name, required CashCategoryKind kind}) async {
    final companyId = ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) throw const CashException(type: CashFailureType.unauthorized, cause: 'No company');
    final created = await ref.read(cashRepositoryProvider).createCategory(companyId: companyId, name: name, kind: kind);
    ref.invalidateSelf();
    await future;
    return created;
  }
}
final cashCategoriesProvider = AsyncNotifierProvider<CashCategoriesNotifier, List<CashCategory>>(CashCategoriesNotifier.new);

class ActiveShiftNotifier extends AsyncNotifier<Shift?> {
  @override
  Future<Shift?> build() async {
    final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
    final String? userId = ref.watch(currentMemberProvider.select((m) => m.valueOrNull?.userId));
    if (companyId == null || userId == null) return null;
    return ref.read(cashRepositoryProvider).getActiveShift(companyId, userId);
  }
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
  Future<Shift> openShift({required double openingBalance}) async {
    final companyId = ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) throw const CashException(type: CashFailureType.unauthorized, cause: 'No company');
    final member = ref.read(currentMemberProvider).valueOrNull;
    if (member == null) throw const CashException(type: CashFailureType.unauthorized, cause: 'No member');
    if (member.userId.trim().isEmpty) {
      // بدون معرّف مستخدم الوردية مش محمية بفهرس «وردية واحدة مفتوحة».
      throw const CashException(
        type: CashFailureType.unauthorized,
        cause: 'Member has no user id.',
      );
    }
    final branchId = ref.read(companyContextProvider).currentBranch?.id;
    final shift = await ref.read(cashRepositoryProvider).openShift(
      companyId: companyId,
      cashierId: member.id,
      userId: member.userId,
      branchId: branchId,
      openingBalance: openingBalance,
    );
    await refresh();
    // Sales that were queued while there was no shift can now be delivered:
    // the person opened the drawer they belong to, so the queue runs itself
    // instead of waiting for the next cold start.
    await ref.read(operationTriggerProvider).triggerIfPossible();
    return shift;
  }
  Future<Shift> closeShift({required double countedCash, String? notes}) async {
    final current = state.valueOrNull;
    if (current == null) throw const CashException(type: CashFailureType.notFound, cause: 'No active shift');
    final shift = await ref.read(cashRepositoryProvider).closeShift(shiftId: current.id, countedCash: countedCash, notes: notes);
    await refresh();
    DataInvalidation.afterCashMovementFromNotifier(ref);
    ref.invalidate(todayShiftsProvider);
    // Closing the shift of an earlier day unblocks the queue as well.
    await ref.read(operationTriggerProvider).triggerIfPossible();
    return shift;
  }
}
final activeShiftProvider = AsyncNotifierProvider<ActiveShiftNotifier, Shift?>(ActiveShiftNotifier.new);

/// Every shift opened today, open and closed: the screen that answers «كل
/// مندوب معاه كام، وقفل إزاي».
final todayShiftsProvider = FutureProvider<List<Shift>>((ref) async {
  final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
  if (companyId == null) return const <Shift>[];
  return ref.read(cashRepositoryProvider).listShifts(companyId, DateTime.now());
});

final shiftByIdProvider = FutureProvider.family<Shift, String>((ref, String id) async {
  return ref.read(cashRepositoryProvider).getShiftById(id);
});

final shiftTransactionsProvider = FutureProvider.family<List<CashTransaction>, String>((ref, String shiftId) async {
  final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
  if (companyId == null) return const <CashTransaction>[];
  return ref.read(cashRepositoryProvider).listTransactions(companyId: companyId, shiftId: shiftId, limit: 10000);
});

/// «المتوقع» لوردية واحدة: الافتتاحي + صافي حركاتها، بنفس `computeShiftTotals`
/// اللي تقرير الوردية بيستخدمه. مصدر واحد لكل الشاشات: جدول الورديات
/// (صف + إجمالي)، كارت الخزنة، وديالوج الإغلاق.
///
/// بيرجع `null` طول ما الحركات ما وصلتش، عشان ما حدش يعرض الافتتاحي على إنه
/// «متوقع» — ده كان بيخلي الكاشير يعدّ على 500 والفرق يطلع وهمي.
typedef ShiftExpectedArgs = ({String shiftId, double openingBalance});

final shiftExpectedProvider = FutureProvider.autoDispose
    .family<double, ShiftExpectedArgs>((ref, ShiftExpectedArgs args) async {
  final List<CashTransaction> txs =
      await ref.watch(shiftTransactionsProvider(args.shiftId).future);
  return computeShiftTotals(txs).expectedFrom(args.openingBalance);
});

/// النقد المتاح في درج الوردية المفتوحة: الافتتاحي + الوارد − الصادر، على
/// حركات الوردية نفسها. ده نفس الأساس اللي تقرير الوردية بيحسبه، وبيستخدم
/// في التحقق من أي حركة صادر بدل الرصيد التراكمي للحساب.
/// `null` لما مفيش وردية مفتوحة.
final shiftAvailableCashProvider = FutureProvider<double?>((ref) async {
  final Shift? shift = await ref.watch(activeShiftProvider.future);
  if (shift == null) return null;

  final List<CashTransaction> transactions =
      await ref.watch(shiftTransactionsProvider(shift.id).future);

  double available = shift.openingBalance;
  for (final CashTransaction tx in transactions) {
    // Historical rows only: the float used to be written as a cash movement.
    // It is already counted through openingBalance, so counting it again
    // would double the float and let the drawer go negative unnoticed.
    if (tx.sourceType == 'shift_opening') {
      continue;
    }
    available += tx.direction == CashDirection.inFlow ? tx.amount : -tx.amount;
  }
  return available;
});
