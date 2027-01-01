// lib/features/cash/presentation/providers/cash_providers.dart

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/operation_trigger.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/members_providers.dart';
// ✅ تم حذف استيراد company_context_state.dart
import '../../data/datasources/cash_remote_datasource.dart';
import '../../data/repositories/cash_repository_impl.dart';
import '../../../../core/cache/json_local_cache.dart';
import '../../../../core/cache/local_cache_provider.dart';
import '../../data/treasury_cache.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/shift_totals.dart';
import '../../domain/entities/cash_report_entities.dart';
import '../../data/local/open_shift_cache.dart';
import '../../domain/repositories/cash_repository.dart';
import '../../../../core/utils/post_commit.dart';

final Provider<CashRepository> cashRepositoryProvider = Provider<CashRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return CashRepositoryImpl(CashRemoteDataSource(client));
});

/// مزوّد اتسأل قبل ما سياق الشركة يوصل: بيفضل **معلّق**.
///
/// رجوع قيمة فاضية هنا بيتسجّل `AsyncData`، فـ`hasValue` بيبقى true والشاشة
/// بتعتبر الأرقام وصلت وتعرض صفر. على الحي ده كان بيطلّع «إجمالي النقدية
/// 0.00» لحد ما الشركة توصل (طارق، ٢٥ ديسمبر، build 1580). الانتظار هنا
/// بيخلّي الحالة «بتتحمّل» زي ما هي فعلًا، والشاشة بتعرض «—».
Future<T> _pendingUntilCompany<T>() => Completer<T>().future;

/// الأرصدة لسه مش معروفة؟
///
/// `hasValue` لوحده مش كفاية: إعادة الجلب بتحافظ على القيمة القديمة، فالكارت
/// بيفضل يعرض رقم قديم (أو صفر من أول تحميل) وكأنه حقيقة. القاعدة: أي
/// `isLoading` أو `isRefreshing` معناها «—» مش رقم.
bool cashBalancesPending(AsyncValue<Object?> value) =>
    !value.hasValue || value.isLoading || value.isRefreshing;

class CashOverviewNotifier extends AsyncNotifier<CashOverview> {
  @override
  Future<CashOverview> build() async {
    final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
    if (companyId == null) return _pendingUntilCompany<CashOverview>();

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
  if (companyId == null) return _pendingUntilCompany<CashFlowSummary>();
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
    if (companyId == null) {
      return _pendingUntilCompany<List<CashTransaction>>();
    }
    return ref.read(cashRepositoryProvider).listTransactions(companyId: companyId, limit: 200);
  }
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
  Future<void> addManual({required String accountId, String? branchId, String? categoryId, required CashDirection direction, required double amount, String? reference, String? notes, DateTime? transactionDate, String? counterpartCode}) async {
    final companyId = _requireCompanyId();
    await ref.read(cashRepositoryProvider).recordManualTransaction(companyId: companyId, accountId: accountId, branchId: branchId, categoryId: categoryId, direction: direction, amount: amount, reference: reference, notes: notes, transactionDate: transactionDate, counterpartCode: counterpartCode);
    // الحركة بتحرّك الخزنة **وتقرير الخزنة** وحركات الوردية المفتوحة.
    // `caller` عشان النوتيفاير ما ينضّفش نفسه: `refresh()` تحت هي اللي
    // بتحدّث القايمة دي.
    DataInvalidation.afterCashMovementFromNotifier(
      ref,
      caller: cashTransactionsProvider,
    );
    await PostCommit.run('تحديث حركات الخزنة', refresh);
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
    if (companyId == null) return _pendingUntilCompany<List<CashAccount>>();
    return ref.read(cashRepositoryProvider).listAccounts(companyId);
  }
  Future<CashAccount> create({required String name, required CashAccountType type}) async {
    final companyId = ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) throw const CashException(type: CashFailureType.unauthorized, cause: 'No company');
    final created = await ref.read(cashRepositoryProvider).createAccount(companyId: companyId, name: name, type: type);
    ref.invalidateSelf();
    ref.invalidate(cashOverviewProvider);
    await PostCommit.run('تحديث قايمة الخزائن', () async { await future; });
    return created;
  }
}
/// أرصدة الخزائن (`treasuries`) — خزنة الفرع وعهد المندوبين.
///
/// الشاشة كانت بتعرض «حسابات» نقدية بدل الخزائن، فعهدة المندوب مكانت
/// موجودة أصلًا. الرصيد هنا محسوب من حركات حساب كل خزنة (وارد − منصرف).
/// خزنة الشركة — بقراءة من الجهاز لما النت يقطع.
///
/// قراءة ناجحة بتتحفظ على الجهاز، وقراءة فاشلة بترجع آخر نسخة. لو مفيش نسخة
/// الخطأ بيطلع زي الأول: «مفيش رقم» أصدق من رقم مخترع.
final FutureProvider<List<TreasuryBalance>> treasuryBalancesProvider =
    FutureProvider<List<TreasuryBalance>>((Ref ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select((s) => s.currentCompany?.id),
  );
  if (companyId == null) return _pendingUntilCompany<List<TreasuryBalance>>();

  // الكاش مابيعطّلش الرقم: القراءة الحيّة الأول، والحفظ في الخلفية. الانتظار
  // على تخزين محلي قبل ما نعرض الرصيد كان بيبطّئ الشاشة (وفي الاختبارات
  // بيعلّقها) من غير أي فايدة.
  try {
    final List<TreasuryBalance> fresh =
        await ref.read(cashRepositoryProvider).getTreasuryBalances(companyId);
    final JsonLocalCache? cache = ref.read(jsonLocalCacheProvider).valueOrNull;
    if (cache != null) {
      unawaited(cache.saveList(
        prefix: treasuryCachePrefix,
        companyId: companyId,
        items: encodeTreasuryBalances(fresh),
      ));
    }
    return fresh;
  } on Object {
    // الشبكة قطعت: بنقرا آخر نسخة محفوظة من الكاش اللي محمّل بالفعل.
    //
    // **ما بنستناش** `jsonLocalCacheProvider.future` هنا: الاستنى عليه
    // (حتى بسقف زمني) بيسيب Timer شغّال بعد ما الشاشة تتقفل، وده بيفشّل
    // اختبارات الواجهة اللي بتفتح الشاشة وتقفلها. لو الكاش لسه ما اتحمّلش
    // (أول ثانية في حياة التطبيق) بنرمي الخطأ زي الأول — مفيش رقم أحسن من
    // رقم غلط.
    final JsonLocalCache? cache =
        ref.read(jsonLocalCacheProvider).valueOrNull;
    final List<Map<String, dynamic>>? rows =
        cache?.loadList(prefix: treasuryCachePrefix, companyId: companyId);
    if (rows == null) rethrow;
    return decodeTreasuryBalances(rows);
  }
});

/// وقت آخر نسخة محفوظة من الخزنة — للبانر «بيانات آخر تحديث».
final FutureProvider<DateTime?> treasuryDataAsOfProvider =
    FutureProvider<DateTime?>((Ref ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select((s) => s.currentCompany?.id),
  );
  if (companyId == null) return null;
  try {
    final JsonLocalCache cache = await ref.watch(jsonLocalCacheProvider.future);
    return cache.savedAt(prefix: treasuryCachePrefix, companyId: companyId);
  } on Object {
    return null;
  }
});

final cashAccountsProvider = AsyncNotifierProvider<CashAccountsNotifier, List<CashAccount>>(CashAccountsNotifier.new);

class CashCategoriesNotifier extends AsyncNotifier<List<CashCategory>> {
  @override
  Future<List<CashCategory>> build() async {
    final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
    if (companyId == null) {
      return _pendingUntilCompany<List<CashCategory>>();
    }
    return ref.read(cashRepositoryProvider).listCategories(companyId);
  }
  Future<CashCategory> create({required String name, required CashCategoryKind kind}) async {
    final companyId = ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) throw const CashException(type: CashFailureType.unauthorized, cause: 'No company');
    final created = await ref.read(cashRepositoryProvider).createCategory(companyId: companyId, name: name, kind: kind);
    ref.invalidateSelf();
    await PostCommit.run('تحديث قايمة تصنيفات الخزنة', () async { await future; });
    return created;
  }
}
final cashCategoriesProvider = AsyncNotifierProvider<CashCategoriesNotifier, List<CashCategory>>(CashCategoriesNotifier.new);

class ActiveShiftNotifier extends AsyncNotifier<Shift?> {
  @override
  Future<Shift?> build() async {
    final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
    final AsyncValue<CompanyMember?> memberAsync = ref.watch(currentMemberProvider);
    final String? userId = memberAsync.valueOrNull?.userId;
    // لسه مش عارفين الشركة أو المستخدم: «مفيش وردية» مش معناها «الوردية
    // مقفولة». الرجوع بـ`null` هنا كان بيخلي الشريط العلوي يقول «وردية
    // مقفولة» والخزنة تعرض «لا توجد وردية مفتوحة» أول ثانية ونص، وبعدها
    // يتحول لـ«وردية مفتوحة» (طارق، ٢٥ ديسمبر).
    if (companyId == null || (!memberAsync.hasValue && memberAsync.isLoading)) {
      return _pendingUntilCompany<Shift?>();
    }
    if (userId == null) return null;
    final Shift? shift =
        await ref.read(cashRepositoryProvider).getActiveShift(companyId, userId);
    // اللقطة المحلية مرآة للسيرفر: كل رد ناجح بيكتبها أو بيمسحها. اللي
    // بيفضل مكشوف هو وردية اتقفلت من جهاز تاني والجهاز ده لسه أوفلاين.
    if (shift == null) {
      await OpenShiftCache.forget();
    } else {
      await OpenShiftCache.remember(shift);
    }
    return shift;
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
    await OpenShiftCache.remember(shift);
    await PostCommit.run('تحديث الوردية المفتوحة', refresh);
    // رصيد الافتتاح حركة نقدية: من غير التنضيف ده شاشة الخزنة بتفضل على
    // 0.00 بعد فتح وردية بألف (اتشاف على شركة جديدة، ٢٥ ديسمبر).
    DataInvalidation.afterCashMovementFromNotifier(
      ref,
      caller: activeShiftProvider,
    );
    ref.invalidate(todayShiftsProvider);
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
    await OpenShiftCache.forget();
    await PostCommit.run('تحديث الوردية بعد القفل', refresh);
    DataInvalidation.afterCashMovementFromNotifier(
      ref,
      caller: activeShiftProvider,
    );
    ref.invalidate(todayShiftsProvider);
    // Closing the shift of an earlier day unblocks the queue as well.
    await ref.read(operationTriggerProvider).triggerIfPossible();
    return shift;
  }
}
final activeShiftProvider = AsyncNotifierProvider<ActiveShiftNotifier, Shift?>(ActiveShiftNotifier.new);

/// معرّف الوردية اللي الحركة النقدية دي بتتحسب عليها.
///
/// الوردية الحية الأول. لو مفيش — وده اللي بيحصل لما التطبيق يتفتح وهو
/// أوفلاين — بنرجع للقطة المحلية ([OpenShiftCache]) بشرط إنها لنفس الشركة
/// ونفس الشخص ولسه في العمر المسموح والحركة بعد افتتاحها.
Future<String?> resolveCashShiftId(WidgetRef ref, {required DateTime at}) async {
  final String? activeId = ref.read(activeShiftProvider).valueOrNull?.id;
  if (activeId != null) return activeId;

  final String? companyId =
      ref.read(companyContextProvider).currentCompany?.id;
  final String? userId = ref.read(currentMemberProvider).valueOrNull?.userId;
  if (companyId == null || userId == null || userId.isEmpty) return null;

  final CachedOpenShift? cached = await OpenShiftCache.read(
    companyId: companyId,
    userId: userId,
  );
  return OpenShiftCache.pickShiftId(
    activeShiftId: null,
    cached: cached,
    at: at,
  );
}

/// Every shift opened today, open and closed: the screen that answers «كل
/// مندوب معاه كام، وقفل إزاي».
final todayShiftsProvider = FutureProvider<List<Shift>>((ref) async {
  final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
  if (companyId == null) return const <Shift>[];
  return ref.read(cashRepositoryProvider).listShifts(companyId, DateTime.now());
});

/// كل الورديات المفتوحة في الشركة، حتى اللي فتحت يوم سابق.
///
/// `todayShiftsProvider` بيبدأ من نص الليل، فوردية أمس المفتوحة مش موجودة فيه —
/// وهي بالظبط اللي الشاشة لازم تحذّر منها.
final openShiftsProvider = FutureProvider<List<Shift>>((ref) async {
  final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
  if (companyId == null) return const <Shift>[];
  return ref.read(cashRepositoryProvider).listOpenShifts(companyId);
});

/// الورديات المفتوحة اللي فتحت في يوم شغل سابق (قبل النهاردة).
final staleOpenShiftsProvider = FutureProvider<List<Shift>>((ref) async {
  final List<Shift> open = await ref.watch(openShiftsProvider.future);
  final DateTime now = DateTime.now();
  return <Shift>[
    for (final Shift shift in open)
      if (shift.isFromPreviousDay(now)) shift,
  ];
});

final shiftByIdProvider = FutureProvider.family<Shift, String>((ref, String id) async {
  return ref.read(cashRepositoryProvider).getShiftById(id);
});

final shiftTransactionsProvider = FutureProvider.family<List<CashTransaction>, String>((ref, String shiftId) async {
  final companyId = ref.watch(companyContextProvider.select((s) => s.currentCompany?.id));
  if (companyId == null) {
    return _pendingUntilCompany<List<CashTransaction>>();
  }
  return ref.read(cashRepositoryProvider).listTransactions(companyId: companyId, shiftId: shiftId, limit: 10000);
});

/// «المتوقع» لوردية واحدة: الافتتاحي + صافي حركاتها، بنفس `computeShiftTotals`
/// اللي تقرير الوردية بيستخدمه. مصدر واحد لكل الشاشات: جدول الورديات
/// (صف + إجمالي)، كارت الخزنة، وشيت القفل.
typedef ShiftExpectedArgs = ({String shiftId, double openingBalance});

/// ملخص وردية واحدة في تحميل واحد: المتوقع، آخر حركة، وتفصيل صافي النقد
/// (بيع نقدي / مرتجعات / دفعة مورد / أخرى). الشاشة وشيت القفل والتقرير
/// بيقروا من هنا بدل ما كل واحد يحمّل الحركات ويحسب لوحده.
class ShiftSummary {
  const ShiftSummary({required this.totals, required this.expected});

  final ShiftTotals totals;
  final double expected;

  DateTime? get lastMovement => totals.lastMovement;
}

/// مش autoDispose: لما الشاشة تتبني تاني (رجوع للخزنة) أو يحصل تحديث،
/// المزوّد بيفضل شايل آخر قيمة معروفة، فبوكس «المتوقع» ماينقلبش «—» لمجرد
/// إعادة جلب بينما الهيدر لسه بيعرض رقمه (طارق، ٢٥ ديسمبر).
final shiftSummaryProvider =
    FutureProvider.family<ShiftSummary, ShiftExpectedArgs>((ref, ShiftExpectedArgs args) async {
  final List<CashTransaction> txs =
      await ref.watch(shiftTransactionsProvider(args.shiftId).future);
  final ShiftTotals totals = computeShiftTotals(txs);
  return ShiftSummary(
    totals: totals,
    expected: totals.expectedFrom(args.openingBalance),
  );
});

/// ملخصات كل الورديات المفتوحة في **استعلام واحد**.
///
/// شاشة الورديات كانت بتعمل استعلام لكل وردية مفتوحة (٣ ورديات = ٣ رحلات
/// متتالية على مسار الفتح). هنا بنجيب حركاتهم كلهم مرة واحدة وبنقسّمهم على
/// الورديات في الذاكرة — نفس `computeShiftTotals` ونفس `expectedFrom`، فالرقم
/// مابيتغيّرش.
final openShiftSummariesProvider =
    FutureProvider<Map<String, ShiftSummary>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select((s) => s.currentCompany?.id),
  );
  final List<Shift> shifts = await ref.watch(openShiftsProvider.future);
  if (companyId == null) return _pendingUntilCompany<Map<String, ShiftSummary>>();
  if (shifts.isEmpty) return const <String, ShiftSummary>{};

  final List<CashTransaction> txs =
      await ref.read(cashRepositoryProvider).listTransactionsForShifts(
            companyId: companyId,
            shiftIds: <String>[for (final Shift s in shifts) s.id],
          );
  final Map<String, List<CashTransaction>> byShift =
      <String, List<CashTransaction>>{};
  for (final CashTransaction tx in txs) {
    final String? id = tx.shiftId;
    if (id == null) continue;
    (byShift[id] ??= <CashTransaction>[]).add(tx);
  }
  return <String, ShiftSummary>{
    for (final Shift shift in shifts)
      shift.id: () {
        final ShiftTotals totals =
            computeShiftTotals(byShift[shift.id] ?? const <CashTransaction>[]);
        return ShiftSummary(
          totals: totals,
          expected: totals.expectedFrom(shift.openingBalance),
        );
      }(),
  };
});

/// المتوقع كرقم. بيلفّ على [shiftSummaryProvider] عشان يفضل مصدر واحد.
///
/// بيرجع `null` طول ما الحركات ما وصلتش، عشان ما حدش يعرض الافتتاحي على إنه
/// «متوقع» — ده كان بيخلي الكاشير يعدّ على 500 والفرق يطلع وهمي.
final shiftExpectedProvider =
    FutureProvider.family<double, ShiftExpectedArgs>((ref, ShiftExpectedArgs args) async {
  final ShiftSummary summary = await ref.watch(shiftSummaryProvider(args).future);
  return summary.expected;
});

/// النقد المتاح في درج الوردية المفتوحة = «المتوقع» نفسه: الافتتاحي + صافي
/// حركات الوردية. قبل كده كان بيعيد الحساب بإيده (نفس الأرقام مكتوبة تاني)،
/// وده اللي بيخلي رقمين يتفرقوا مع أول تعديل في المعادلة.
/// `null` لما مفيش وردية مفتوحة.
final shiftAvailableCashProvider = FutureProvider<double?>((ref) async {
  final Shift? shift = await ref.watch(activeShiftProvider.future);
  if (shift == null) return null;
  final ShiftSummary summary = await ref.watch(
    shiftSummaryProvider((
      shiftId: shift.id,
      openingBalance: shift.openingBalance,
    )).future,
  );
  return summary.expected;
});

/// نقد الدرج مقسوم زي ما الشاشة بتعرضه: نقد الفرع لوحده، وعهد المندوبين
/// لوحدها. الدرج الرئيسي = خزائن `main` + أي حساب نقدي من غير خزنة؛ عهدة
/// المندوب برّه الدرج ومش بتتحسب معاه.
class DrawerCash {
  const DrawerCash({
    required this.branchCash,
    required this.repCustody,
    required this.repCount,
    this.otherAccounts = 0,
  });

  static const DrawerCash empty =
      DrawerCash(branchCash: 0, repCustody: 0, repCount: 0);

  /// **كاش الدرج بس**: خزائن `kind = 'main'`.
  final double branchCash;
  final double repCustody;
  final int repCount;

  /// أرصدة حسابات مش نقدية (بطاقة/بنك/إنستاباي) — **مش في الدرج**.
  ///
  /// قبل كده كانت بتتجمع مع النقد، فشاشة الورديات قالت «نقد في الدرج
  /// 45,375.65» وفيه 291.20 بطاقة جواه. الكاشير بيعدّ كاش الدرج في الآخر،
  /// فرقم فيه بطاقة معناه إقفال بفرق مش حقيقي.
  final double otherAccounts;
}

final drawerCashProvider = FutureProvider<DrawerCash>((ref) async {
  final List<TreasuryBalance> treasuries =
      await ref.watch(treasuryBalancesProvider.future);

  // `treasuries.kind` فيه `main` و`rep_custody`، وأي حساب نقدي **من غير
  // خزنة** بيوصل هنا كصف `kind = 'account'` (سنتيز من `cash_accounts`).
  // الدرج = `main` بس؛ `account` = حسابات بطاقة/بنك/إنستاباي → برة الدرج.
  double branch = 0;
  double reps = 0;
  int repCount = 0;
  double other = 0;
  for (final TreasuryBalance treasury in treasuries) {
    if (treasury.isRepCustody) {
      reps += treasury.balance;
      repCount++;
    } else if (treasury.kind == 'main') {
      branch += treasury.balance;
    } else {
      other += treasury.balance;
    }
  }
  return DrawerCash(
    branchCash: branch,
    repCustody: reps,
    repCount: repCount,
    otherAccounts: other,
  );
});
