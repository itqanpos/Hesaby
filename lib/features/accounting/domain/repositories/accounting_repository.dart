// lib/features/accounting/domain/repositories/accounting_repository.dart

import '../entities/accounting_reports.dart';
import '../entities/posting_error.dart';
import '../entities/opening_balances.dart';
import '../entities/gl_account.dart';
import '../entities/journal_entry.dart';
import '../entities/ledger.dart';
import '../entities/unposted_cash.dart';

/// A failure the accounting screen can show as it is.
class AccountingException implements Exception {
  const AccountingException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Everything the accounting screens read and the three things they write.
///
/// Posting a document is not here on purpose: sales, purchases, expenses and
/// payments post themselves from the database, so the app can never leave a
/// document without its entry.
abstract interface class AccountingRepository {
  Future<List<GlAccount>> getAccounts(String companyId);

  /// The latest entries of the company inside the window, newest first.
  Future<List<JournalEntryRow>> getEntries({
    required String companyId,
    required DateTime from,
    required DateTime to,
    int limit = 300,
  });

  /// The lines of those entries, grouped by entry id.
  Future<Map<String, List<JournalEntryLine>>> getLines({
    required String companyId,
    required List<String> entryIds,
  });

  /// حركات الخزنة اللي مالهاش قيد محاسبي، بنوع المصدر والعدد والمبلغ.
  Future<List<UnpostedCashRow>> getUnpostedCashMovements(String companyId);

  /// دفتر أستاذ حساب واحد — محسوب على السيرفر.
  Future<Ledger> getLedger({
    required String companyId,
    required String accountCode,
    required DateTime from,
    required DateTime to,
  });

  Future<TrialBalance> getTrialBalance({
    required String companyId,
    required DateTime from,
    required DateTime to,
  });

  Future<BalanceSheet> getBalanceSheet({
    required String companyId,
    required DateTime asOf,
  });

  Future<IncomeStatement> getIncomeStatement({
    required String companyId,
    required DateTime from,
    required DateTime to,
  });

  Future<VatReport> getVatReport({
    required String companyId,
    required DateTime from,
    required DateTime to,
  });

  /// The month the company's fiscal year starts in (1 = January).
  Future<int> getFiscalYearStartMonth(String companyId);

  Future<void> setFiscalYearStartMonth(String companyId, int month);

  Future<void> createAccount({
    required String companyId,
    required String code,
    required String name,
    required GlAccountKind kind,
    required GlNormalSide normalSide,
    String? parentCode,
  });

  Future<void> updateAccount({
    required String accountId,
    required String name,
    required bool isActive,
  });

  /// Posts a manual entry. Returns the entry id.
  ///
  /// [clientUuid] is generated once per save so a retry after a dropped
  /// connection returns the same entry instead of posting twice.
  Future<String> postManualEntry({
    required String companyId,
    required DateTime date,
    required String memo,
    required List<JournalLine> lines,
    required String clientUuid,
  });

  /// Posts the mirror of an entry. Nothing is deleted from the journal.
  Future<void> reverseEntry(String entryId);

  /// Documents that saved but whose entry could not be posted.
  Future<List<PostingError>> getPostingErrors(String companyId);

  /// رصيد «حركات خزنة غير مصنفة» (1299). المفروض صفر دايمًا.
  Future<double> getUnclassifiedCashBalance(String companyId);

  /// Tries to post the document again and clears its error when it works.
  Future<void> retryPosting({
    required String companyId,
    required String sourceType,
    required String sourceId,
  });

  /// The opening entry of the company, or null when there is none yet.
  Future<OpeningBalances?> getOpeningBalances(String companyId);

  /// سطور القيد الافتتاحي (كود الحساب، اسمه، مدين، دائن).
  Future<List<OpeningLine>> getOpeningLines(String companyId);

  /// Posts the opening entry. [asOf] defaults to the fiscal year start.
  /// Returns the entry id; a second call returns the same entry.
  Future<String> postOpeningBalances({
    required String companyId,
    required List<JournalLine> lines,
    DateTime? asOf,
  });
}
