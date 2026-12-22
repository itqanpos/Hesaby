import 'dart:async';
// lib/features/accounting/presentation/providers/accounting_providers.dart

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../data/datasources/accounting_remote_datasource.dart';
import '../../data/repositories/accounting_repository_impl.dart';
import '../../domain/entities/accounting_reports.dart';
import '../../domain/entities/gl_account.dart';
import '../../domain/entities/journal_entry.dart';
import '../../domain/entities/ledger.dart';
import '../../domain/entities/unposted_cash.dart';
import '../../domain/entities/posting_error.dart';
import '../../domain/entities/opening_balances.dart';
import '../../domain/repositories/accounting_repository.dart';

final Provider<AccountingRepository> accountingRepositoryProvider =
    Provider<AccountingRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return AccountingRepositoryImpl(AccountingRemoteDataSource(client));
});

String? _companyId(Ref ref) => ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );

/// The company every accounting screen works on.
final Provider<String?> activeCompanyIdProvider =
    Provider<String?>((ref) => _companyId(ref));

/// The window a report covers, with an open end closed to today.
({DateTime from, DateTime to}) _window(ReportPeriod period) {
  final DateTime now = DateTime.now();
  final DateTime to = period.toDate ?? now;
  final DateTime from = period.fromDate ??
      DateTime(to.year, to.month, to.day).subtract(const Duration(days: 89));
  return (from: from, to: to);
}

/// The chart of accounts, ordered by code.
final FutureProvider<List<GlAccount>> glAccountsProvider =
    FutureProvider<List<GlAccount>>((ref) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return const <GlAccount>[];
  }
  return ref.watch(accountingRepositoryProvider).getAccounts(companyId);
});

/// The opening entry of the company, or null when none is posted.
final FutureProvider<OpeningBalances?> openingBalancesProvider =
    FutureProvider<OpeningBalances?>((ref) async {
  final CompanyContextState context = ref.watch(companyContextProvider);
  final String? companyId = context.currentCompany?.id;

  if (companyId == null) {
    // **الشركة لسه مش معروفة ≠ مفيش قيد افتتاحي.**
    //
    // `null` معناها «الشركة اتقرأت، ومفيش قيد افتتاحي» — الشاشة بتعرض الفورم
    // فاضي في الحالة دي، وده صح. لكن لما الشركة نفسها لسه بتتحمّل، إرجاع
    // `null` بيخلي الشاشة تعرض فورم بأصفار وكأن الشركة مفيهاش قيد — وهي
    // ماقرأتش القاعدة أصلًا. ده اللي محمد شافه: قيد مرحّل فيه 172 ألف،
    // والشاشة بتوري أصفار.
    //
    // فبنفضل في حالة انتظار لحد ما الشركة توصل؛ Riverpod بيعيد تشغيل
    // الـprovider لوحده لما `currentCompany` أو `status` يتغيّروا.
    if (context.status == CompanyContextStatus.initial ||
        context.status == CompanyContextStatus.loadingCompanies) {
      return Completer<OpeningBalances?>().future;
    }
    // الشركة اتقرأت فعلًا ومفيش شركة مختارة (مستخدم بلا شركة) — مفيش قيد.
    return null;
  }
  return ref.watch(accountingRepositoryProvider).getOpeningBalances(companyId);
});

/// سطور القيد الافتتاحي المرحّل (للعرض).
final AutoDisposeFutureProviderFamily<List<OpeningLine>, String>
    openingLinesProvider =
    FutureProvider.autoDispose.family<List<OpeningLine>, String>(
        (Ref ref, String companyId) async {
  return ref.watch(accountingRepositoryProvider).getOpeningLines(companyId);
});

/// Documents whose journal entry could not be posted.
final FutureProvider<List<PostingError>> postingErrorsProvider =
    FutureProvider<List<PostingError>>((ref) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return const <PostingError>[];
  }
  return ref.watch(accountingRepositoryProvider).getPostingErrors(companyId);
});

/// رصيد «حركات خزنة غير مصنفة» (1299). المفروض صفر: أي رصيد معناه حركات
/// خزنة يدوية لسه محتاجة تصنيف من المحاسب.
final FutureProvider<double> unclassifiedCashBalanceProvider =
    FutureProvider<double>((ref) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return 0;
  }
  return ref
      .watch(accountingRepositoryProvider)
      .getUnclassifiedCashBalance(companyId);
});

/// The month the fiscal year starts in, 1 = January.
final FutureProvider<int> fiscalYearStartProvider = FutureProvider<int>((ref) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return 1;
  }
  return ref.watch(accountingRepositoryProvider).getFiscalYearStartMonth(companyId);
});

/// The journal for a window, newest first.
final FutureProviderFamily<List<JournalEntryRow>, ReportPeriod> journalProvider =
    FutureProvider.family<List<JournalEntryRow>, ReportPeriod>(
        (ref, ReportPeriod period) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return const <JournalEntryRow>[];
  }
  final ({DateTime from, DateTime to}) window = _window(period);
  return ref.watch(accountingRepositoryProvider).getEntries(
        companyId: companyId,
        from: window.from,
        to: window.to,
      );
});

/// The lines of one entry, for the detail sheet.
final FutureProviderFamily<List<JournalEntryLine>, String> entryLinesProvider =
    FutureProvider.family<List<JournalEntryLine>, String>(
        (ref, String entryId) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return const <JournalEntryLine>[];
  }
  final Map<String, List<JournalEntryLine>> grouped = await ref
      .watch(accountingRepositoryProvider)
      .getLines(companyId: companyId, entryIds: <String>[entryId]);
  return grouped[entryId] ?? const <JournalEntryLine>[];
});

final FutureProviderFamily<TrialBalance, ReportPeriod> trialBalanceProvider =
    FutureProvider.family<TrialBalance, ReportPeriod>(
        (ref, ReportPeriod period) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return TrialBalance.fromRows(const <TrialBalanceRow>[]);
  }
  final ({DateTime from, DateTime to}) window = _window(period);
  return ref.watch(accountingRepositoryProvider).getTrialBalance(
        companyId: companyId,
        from: window.from,
        to: window.to,
      );
});

final FutureProviderFamily<BalanceSheet, DateTime> balanceSheetProvider =
    FutureProvider.family<BalanceSheet, DateTime>((ref, DateTime asOf) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return BalanceSheet(rows: const <BalanceSheetRow>[], asOf: asOf);
  }
  return ref
      .watch(accountingRepositoryProvider)
      .getBalanceSheet(companyId: companyId, asOf: asOf);
});

final FutureProviderFamily<IncomeStatement, ReportPeriod> incomeStatementProvider =
    FutureProvider.family<IncomeStatement, ReportPeriod>(
        (ref, ReportPeriod period) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return const IncomeStatement(rows: <IncomeStatementRow>[]);
  }
  final ({DateTime from, DateTime to}) window = _window(period);
  return ref.watch(accountingRepositoryProvider).getIncomeStatement(
        companyId: companyId,
        from: window.from,
        to: window.to,
      );
});

/// ضريبة القيمة المضافة للفترة: المخرجات والمدخلات من الدفاتر، ومقارنة
/// بضريبة الفواتير. قراءة بس.
final FutureProviderFamily<VatReport, ReportPeriod> vatReportProvider =
    FutureProvider.family<VatReport, ReportPeriod>(
        (ref, ReportPeriod period) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return VatReport.empty;
  }
  final ({DateTime from, DateTime to}) window = _window(period);
  return ref.watch(accountingRepositoryProvider).getVatReport(
        companyId: companyId,
        from: window.from,
        to: window.to,
      );
});

/// Invalidate everything the accounting screens show after a write.
void refreshAccounting(WidgetRef ref) {
  ref.invalidate(glAccountsProvider);
  ref.invalidate(postingErrorsProvider);
  ref.invalidate(openingBalancesProvider);
  ref.invalidate(journalProvider);
  ref.invalidate(trialBalanceProvider);
  ref.invalidate(balanceSheetProvider);
  ref.invalidate(incomeStatementProvider);
}

/// The writes the accounting screens make, each followed by the refresh the
/// screen needs. Kept in one place so a page cannot forget the invalidate.
class AccountingActions {
  AccountingActions(this._ref);

  final WidgetRef _ref;

  AccountingRepository get _repository =>
      _ref.read(accountingRepositoryProvider);

  Future<void> createAccount({
    required String companyId,
    required String code,
    required String name,
    required GlAccountKind kind,
    required GlNormalSide normalSide,
  }) async {
    await _repository.createAccount(
      companyId: companyId,
      code: code,
      name: name,
      kind: kind,
      normalSide: normalSide,
    );
    _ref.invalidate(glAccountsProvider);
  }

  Future<void> updateAccount({
    required String accountId,
    required String name,
    required bool isActive,
  }) async {
    await _repository.updateAccount(
      accountId: accountId,
      name: name,
      isActive: isActive,
    );
    _ref.invalidate(glAccountsProvider);
  }

  Future<String> postManualEntry({
    required String companyId,
    required DateTime date,
    required String memo,
    required List<JournalLine> lines,
    required String clientUuid,
  }) async {
    final String id = await _repository.postManualEntry(
      companyId: companyId,
      date: date,
      memo: memo,
      lines: lines,
      clientUuid: clientUuid,
    );
    refreshAccounting(_ref);
    return id;
  }

  Future<void> reverseEntry(String entryId) async {
    await _repository.reverseEntry(entryId);
    _ref.invalidate(openingBalancesProvider);
    refreshAccounting(_ref);
  }

  Future<void> retryPosting({
    required String companyId,
    required String sourceType,
    required String sourceId,
  }) async {
    await _repository.retryPosting(
      companyId: companyId,
      sourceType: sourceType,
      sourceId: sourceId,
    );
    _ref.invalidate(postingErrorsProvider);
    refreshAccounting(_ref);
  }

  Future<String> postOpeningBalances({
    required String companyId,
    required List<JournalLine> lines,
    DateTime? asOf,
  }) async {
    final String id = await _repository.postOpeningBalances(
      companyId: companyId,
      lines: lines,
      asOf: asOf,
    );
    _ref.invalidate(openingBalancesProvider);
    refreshAccounting(_ref);
    return id;
  }
}

/// مدخلات دفتر الأستاذ: حساب واحد ومدى تاريخي.
class LedgerArgs extends Equatable {
  const LedgerArgs({
    required this.accountCode,
    required this.from,
    required this.to,
  });

  final String accountCode;
  final DateTime from;
  final DateTime to;

  @override
  List<Object?> get props => <Object?>[accountCode, from, to];
}

/// دفتر أستاذ حساب واحد — الحساب والرصيد الجاري محسوبين على السيرفر.
///
/// الدفتر بيتفتح عشان يتأكد من رقم، فلو التطبيق بيحمّل أول ٥٠٠ قيد ويفلتر
/// بعدين، أي شركة شغالة هيطلع لها رصيد ناقص.
final FutureProviderFamily<Ledger?, LedgerArgs> ledgerProvider =
    FutureProvider.family<Ledger?, LedgerArgs>((ref, LedgerArgs args) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return null;
  }
  return ref.watch(accountingRepositoryProvider).getLedger(
        companyId: companyId,
        accountCode: args.accountCode,
        from: args.from,
        to: args.to,
      );
});

/// حركات الخزنة اللي مالهاش قيد — بتتعرض بس لما يكون فيه واحدة على الأقل.
final FutureProvider<List<UnpostedCashRow>> unpostedCashProvider =
    FutureProvider<List<UnpostedCashRow>>((ref) async {
  final String? companyId = _companyId(ref);
  if (companyId == null) {
    return const <UnpostedCashRow>[];
  }
  return ref
      .watch(accountingRepositoryProvider)
      .getUnpostedCashMovements(companyId);
});
