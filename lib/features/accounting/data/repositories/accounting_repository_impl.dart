// lib/features/accounting/data/repositories/accounting_repository_impl.dart

import '../../../../core/money/money.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/entities/accounting_reports.dart';
import '../../domain/entities/gl_account.dart';
import '../../domain/entities/journal_entry.dart';
import '../../domain/entities/ledger.dart';
import '../../domain/entities/unposted_cash.dart';
import '../../domain/entities/posting_error.dart';
import '../../domain/entities/opening_balances.dart';
import '../../domain/repositories/accounting_repository.dart';
import '../datasources/accounting_remote_datasource.dart';

class AccountingRepositoryImpl implements AccountingRepository {
  const AccountingRepositoryImpl(this._remote);

  final AccountingRemoteDataSource _remote;

  @override
  Future<List<GlAccount>> getAccounts(String companyId) async {
    final List<Map<String, dynamic>> rows =
        await _remote.fetchAccounts(companyId);
    return rows.map(GlAccount.fromJson).toList(growable: false);
  }

  @override
  Future<List<JournalEntryRow>> getEntries({
    required String companyId,
    required DateTime from,
    required DateTime to,
    int limit = 300,
  }) async {
    final List<Map<String, dynamic>> rows = await _remote.fetchEntries(
      companyId: companyId,
      from: from,
      to: to,
      limit: limit,
    );
    final List<JournalEntryRow> entries =
        rows.map(JournalEntryRow.fromJson).toList(growable: false);
    if (entries.isEmpty) {
      return entries;
    }

    final Map<String, List<JournalEntryLine>> lines = await getLines(
      companyId: companyId,
      entryIds: entries.map((JournalEntryRow e) => e.id).toList(),
    );
    return entries.map((JournalEntryRow entry) {
      final List<JournalEntryLine> entryLines =
          lines[entry.id] ?? const <JournalEntryLine>[];
      Money debit = Money.zero;
      Money credit = Money.zero;
      for (final JournalEntryLine line in entryLines) {
        debit += line.debit;
        credit += line.credit;
      }
      return entry.withTotals(debit: debit, credit: credit);
    }).toList(growable: false);
  }

  @override
  Future<Map<String, List<JournalEntryLine>>> getLines({
    required String companyId,
    required List<String> entryIds,
  }) async {
    final List<Map<String, dynamic>> rows =
        await _remote.fetchLines(companyId: companyId, entryIds: entryIds);
    final Map<String, List<JournalEntryLine>> grouped =
        <String, List<JournalEntryLine>>{};
    for (final Map<String, dynamic> row in rows) {
      final JournalEntryLine line = JournalEntryLine.fromJson(row);
      grouped.putIfAbsent(line.entryId, () => <JournalEntryLine>[]).add(line);
    }
    return grouped;
  }

  @override
  Future<List<UnpostedCashRow>> getUnpostedCashMovements(
    String companyId,
  ) async {
    final List<Map<String, dynamic>> rows =
        await _remote.unpostedCashMovements(companyId);
    return rows.map(UnpostedCashRow.fromJson).toList(growable: false);
  }

  @override
  Future<Ledger> getLedger({
    required String companyId,
    required String accountCode,
    required DateTime from,
    required DateTime to,
  }) async {
    final List<Map<String, dynamic>> rows = await _remote.accountLedger(
      companyId: companyId,
      accountCode: accountCode,
      from: from,
      to: to,
    );
    return ledgerFromRows(rows);
  }

  @override
  Future<TrialBalance> getTrialBalance({
    required String companyId,
    required DateTime from,
    required DateTime to,
  }) async {
    final List<Map<String, dynamic>> rows =
        await _remote.trialBalance(companyId: companyId, from: from, to: to);
    return TrialBalance.fromRows(
      rows.map(TrialBalanceRow.fromJson).toList(growable: false),
    );
  }

  @override
  Future<BalanceSheet> getBalanceSheet({
    required String companyId,
    required DateTime asOf,
  }) async {
    final List<Map<String, dynamic>> rows =
        await _remote.balanceSheet(companyId: companyId, asOf: asOf);
    return BalanceSheet(
      rows: rows.map(BalanceSheetRow.fromJson).toList(growable: false),
      asOf: asOf,
    );
  }

  @override
  Future<IncomeStatement> getIncomeStatement({
    required String companyId,
    required DateTime from,
    required DateTime to,
  }) async {
    final List<Map<String, dynamic>> rows = await _remote.incomeStatement(
      companyId: companyId,
      from: from,
      to: to,
    );
    return IncomeStatement(
      rows: rows.map(IncomeStatementRow.fromJson).toList(growable: false),
    );
  }

  @override
  Future<VatReport> getVatReport({
    required String companyId,
    required DateTime from,
    required DateTime to,
  }) async {
    final Map<String, dynamic> json = await _remote.vatReport(
      companyId: companyId,
      from: from,
      to: to,
    );
    return VatReport.fromJson(json);
  }

  @override
  Future<int> getFiscalYearStartMonth(String companyId) =>
      _remote.fiscalYearStartMonth(companyId);

  @override
  Future<void> setFiscalYearStartMonth(String companyId, int month) =>
      _remote.setFiscalYearStartMonth(companyId, month);

  @override
  Future<void> createAccount({
    required String companyId,
    required String code,
    required String name,
    required GlAccountKind kind,
    required GlNormalSide normalSide,
    String? parentCode,
  }) =>
      _remote.createAccount(
        companyId: companyId,
        code: code,
        name: name,
        kind: kind.name,
        normalSide: normalSide.name,
        parentCode: parentCode,
      );

  @override
  Future<void> updateAccount({
    required String accountId,
    required String name,
    required bool isActive,
  }) =>
      _remote.updateAccount(
        accountId: accountId,
        name: name,
        isActive: isActive,
      );

  @override
  Future<String> postManualEntry({
    required String companyId,
    required DateTime date,
    required String memo,
    required List<JournalLine> lines,
    required String clientUuid,
  }) =>
      _remote.postManualEntry(
        companyId: companyId,
        date: date,
        memo: memo,
        lines: lines.map((JournalLine l) => l.toJson()).toList(),
        clientUuid: clientUuid,
      );

  @override
  Future<void> reverseEntry(String entryId) => _remote.reverseEntry(entryId);

  @override
  Future<List<PostingError>> getPostingErrors(String companyId) async {
    final List<Map<String, dynamic>> rows =
        await _remote.postingErrors(companyId);
    return rows.map(PostingError.fromJson).toList(growable: false);
  }

  @override
  Future<void> retryPosting({
    required String companyId,
    required String sourceType,
    required String sourceId,
  }) =>
      _remote.retryPosting(
        companyId: companyId,
        sourceType: sourceType,
        sourceId: sourceId,
      );

  @override
  Future<OpeningBalances?> getOpeningBalances(String companyId) async {
    final List<Map<String, dynamic>> rows =
        await _remote.openingBalances(companyId);
    if (rows.isEmpty) {
      return null;
    }
    return OpeningBalances.fromJson(rows.first);
  }

  @override
  Future<List<OpeningLine>> getOpeningLines(String companyId) async {
    final List<Map<String, dynamic>> rows =
        await _remote.openingLines(companyId);
    return rows.map(OpeningLine.fromJson).toList(growable: false);
  }

  @override
  Future<String> postOpeningBalances({
    required String companyId,
    required List<JournalLine> lines,
    DateTime? asOf,
  }) =>
      _remote.postOpeningBalances(
        companyId: companyId,
        lines: lines.map((JournalLine l) => l.toJson()).toList(),
        asOf: asOf,
      );

  @override
  Future<double> getUnclassifiedCashBalance(String companyId) async {
    try {
      return await _remote.unclassifiedCashBalance(companyId);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'تعذّر تحميل رصيد الحركات غير المصنفة',
        error,
        stackTrace,
      );
      rethrow;
    }
  }
}
