// lib/features/cash/data/repositories/cash_repository_impl.dart

import '../../../../core/utils/logger.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/entities/cash_report_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import '../datasources/cash_remote_datasource.dart';

class CashRepositoryImpl implements CashRepository {
  const CashRepositoryImpl(this._remote);
  final CashRemoteDataSource _remote;

  static String _requireString(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is String && v.isNotEmpty) return v;
    throw FormatException('Cash: missing or invalid "$k".');
  }
  static String? _optionalString(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v == null) return null;
    if (v is String) return v.trim().isEmpty ? null : v.trim();
    return v.toString();
  }
  static double _requireDouble(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is num) return v.toDouble();
    if (v is String) {
      final d = double.tryParse(v);
      if (d != null) return d;
    }
    throw FormatException('Cash: "$k" is not numeric.');
  }
  static double? _optionalDouble(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
  static bool _optionalBool(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v.toLowerCase() == 'true';
    return false;
  }
  static DateTime _requireTimestamp(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is DateTime) return v.toUtc();
    if (v is String) {
      final d = DateTime.tryParse(v);
      if (d != null) return d.toUtc();
    }
    throw FormatException('Cash: "$k" is not a timestamp.');
  }
  /// A calendar date (`yyyy-mm-dd`) carries no time and no zone. Converting it
  /// to UTC moves it a day back in every timezone ahead of UTC — Cairo is
  /// UTC+2, so a shift of today became yesterday and the day-boundary rule
  /// refused every cash movement of the day it was opened.
  static DateTime? _optionalDate(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is DateTime) return DateTime(v.year, v.month, v.day);
    if (v is String) {
      final d = DateTime.tryParse(v);
      if (d != null) return DateTime(d.year, d.month, d.day);
    }
    return null;
  }
  static DateTime? _optionalTimestamp(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v == null) return null;
    if (v is DateTime) return v.toUtc();
    if (v is String) return DateTime.tryParse(v)?.toUtc();
    return null;
  }

  static CashAccount _mapAccount(Map<String, dynamic> m) => CashAccount(
    id: _requireString(m, 'id'), companyId: _requireString(m, 'company_id'), name: _requireString(m, 'name'),
    type: CashAccountType.fromString(m['type'] as String?), isActive: _optionalBool(m, 'is_active'), createdAt: _requireTimestamp(m, 'created_at'),
  );

  static CashCategory _mapCategory(Map<String, dynamic> m) => CashCategory(
    id: _requireString(m, 'id'), companyId: _requireString(m, 'company_id'), name: _requireString(m, 'name'),
    kind: CashCategoryKind.fromString(m['kind'] as String?), isSystem: _optionalBool(m, 'is_system'), isActive: _optionalBool(m, 'is_active'),
  );

  static CashTransaction _mapTransaction(
    Map<String, dynamic> m, {
    String? accountName,
    CashAccountType? accountType,
    String? categoryName,
  }) => CashTransaction(
    id: _requireString(m, 'id'), companyId: _requireString(m, 'company_id'), accountId: _requireString(m, 'account_id'),
    accountName: accountName ?? '—',
    accountType: accountType ?? CashAccountType.other,
    shiftId: _optionalString(m, 'shift_id'), branchId: _optionalString(m, 'branch_id'),
    categoryId: _optionalString(m, 'category_id'), categoryName: categoryName,
    direction: CashDirection.fromString(m['direction'] as String?), amount: _requireDouble(m, 'amount'),
    sourceType: _requireString(m, 'source_type'), sourceId: _optionalString(m, 'source_id'),
    reference: _optionalString(m, 'reference'), notes: _optionalString(m, 'notes'), transactionDate: _requireTimestamp(m, 'transaction_date'),
  );

  static Shift _mapShift(Map<String, dynamic> m) => Shift(
    id: _requireString(m, 'id'), companyId: _requireString(m, 'company_id'), cashierId: _requireString(m, 'cashier_id'),
    branchId: _optionalString(m, 'branch_id'), openedAt: _requireTimestamp(m, 'opened_at'), closedAt: _optionalTimestamp(m, 'closed_at'),
    openingBalance: _requireDouble(m, 'opening_balance'), expectedClosingBalance: _optionalDouble(m, 'expected_closing_balance'),
    actualClosingBalance: _optionalDouble(m, 'actual_closing_balance'), difference: _optionalDouble(m, 'difference'),
    status: _requireString(m, 'status'), notes: _optionalString(m, 'notes'),
    userId: _optionalString(m, 'user_id'),
    businessDate: _optionalDate(m, 'business_date'),
    openingFloat: _optionalDouble(m, 'opening_float'),
    countedCash: _optionalDouble(m, 'counted_cash'),
    variance: _optionalDouble(m, 'variance'),
  );

  @override
  Future<CashFlowSummary> cashReportTotals({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      final Map<String, dynamic> row = await _remote.fetchCashReportTotals(
        companyId: companyId,
        fromDate: fromDate,
        toDate: toDate,
      );
      double read(String key) {
        final Object? v = row[key];
        if (v is num) return v.toDouble();
        if (v is String) return double.tryParse(v) ?? 0;
        return 0;
      }

      final Object? count = row['movements_count'];
      return CashFlowSummary(
        openingBalance: read('opening_balance'),
        totalIn: read('total_in'),
        totalOut: read('total_out'),
        transactionCount: count is num ? count.toInt() : 0,
        cashIn: read('cash_in'),
        cardIn: read('card_in'),
        cashOut: read('cash_out'),
        cardOut: read('card_out'),
      );
    } catch (e, s) {
      throw _unknown(e, s, 'cashReportTotals');
    }
  }

  @override
  Future<List<CashReportBucket>> cashReportBreakdown({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      final List<Map<String, dynamic>> rows =
          await _remote.fetchCashReportBreakdown(
        companyId: companyId,
        fromDate: fromDate,
        toDate: toDate,
      );
      return rows.map((Map<String, dynamic> m) {
        double read(String key) {
          final Object? v = m[key];
          if (v is num) return v.toDouble();
          if (v is String) return double.tryParse(v) ?? 0;
          return 0;
        }

        final Object? count = m['movements_count'];
        final String? sourceType = m['source_type'] as String?;
        final bool isInflow = (m['direction'] as String?) == 'in';
        return CashReportBucket(
          isAccount: (m['bucket_kind'] as String?) == 'account',
          bucketId: m['bucket_id'] as String?,
          bucketName: m['bucket_name'] as String?,
          sourceType: sourceType,
          isReversal: bucketIsReversal(
            serverFlag: m['is_reversal'],
            isInflow: isInflow,
            sourceType: sourceType,
          ),
          isInflow: isInflow,
          total: read('total'),
          count: count is num ? count.toInt() : 0,
        );
      }).toList(growable: false);
    } catch (e, s) {
      throw _unknown(e, s, 'cashReportBreakdown');
    }
  }

  @override
  Future<List<CashAccount>> listAccounts(String companyId) async {
    try {
      return (await _remote.fetchAccounts(companyId)).map(_mapAccount).toList();
    } catch (e, s) { throw _unknown(e, s, 'listAccounts'); }
  }

  @override
  Future<List<TreasuryBalance>> getTreasuryBalances(String companyId) async {
    try {
      final List<Map<String, dynamic>> treasuryRows =
          await _remote.fetchTreasuries(companyId);
      final List<Map<String, dynamic>> repRows =
          await _remote.fetchSalesReps(companyId);
      final List<Map<String, dynamic>> txRows =
          await _remote.fetchAllTransactionsForBalance(companyId);

      // اسم المندوب: الجدول مش في ميجريشنز الريبو، فبناخد أول عمود اسم موجود.
      final Map<String, String> repNames = <String, String>{};
      for (final Map<String, dynamic> rep in repRows) {
        final Object? id = rep['id'];
        if (id is! String) continue;
        final Object? name =
            rep['full_name'] ?? rep['name'] ?? rep['rep_name'] ?? rep['code'];
        if (name is String && name.trim().isNotEmpty) {
          repNames[id] = name.trim();
        }
      }

      // رصيدين: واحد بالحساب (الطريق العادي) وواحد بالخزنة. خزنة العهدة
      // ممكن تكون من غير `cash_account_id` (عهدة خالد إبراهيم 2,500 في
      // شركة الأمانة)، فلو حسبنا بالحساب بس تظهر 0.00 والفلوس تختفي من
      // التفصيل — ده اللي QA شافه: الإجمالي صح والتفصيل ناقص.
      final Map<String, double> balances = <String, double>{};
      final Map<String, double> treasuryBalances = <String, double>{};
      for (final Map<String, dynamic> row in txRows) {
        final double amount = _parseNum(row['amount']);
        final bool isIn = (row['direction'] as String?) == 'in';
        final double delta = isIn ? amount : -amount;
        final Object? accId = row['account_id'];
        if (accId is String) {
          balances[accId] = (balances[accId] ?? 0) + delta;
        }
        final Object? treasuryId = row['treasury_id'];
        if (treasuryId is String) {
          treasuryBalances[treasuryId] =
              (treasuryBalances[treasuryId] ?? 0) + delta;
        }
      }

      final List<TreasuryBalance> result = <TreasuryBalance>[];
      final Set<String> coveredAccounts = <String>{};

      for (final Map<String, dynamic> row in treasuryRows) {
        final Object? id = row['id'];
        final Object? cashAccountId = row['cash_account_id'];
        if (cashAccountId is String) coveredAccounts.add(cashAccountId);
        final Object? repId = row['sales_rep_id'];
        result.add(
          TreasuryBalance(
            treasuryId: id is String ? id : null,
            name: (row['name'] as String?)?.trim().isNotEmpty == true
                ? (row['name'] as String).trim()
                : 'خزنة',
            kind: (row['kind'] as String?) ?? 'main',
            cashAccountId: cashAccountId is String ? cashAccountId : null,
            balance: cashAccountId is String
                ? (balances[cashAccountId] ?? 0)
                : (id is String ? (treasuryBalances[id] ?? 0) : 0),
            salesRepName: repId is String ? repNames[repId] : null,
            branchId: row['branch_id'] as String?,
          ),
        );
      }

      // حساب نقدي من غير خزنة: الفلوس موجودة، فما ينفعش تختفي من الإجمالي.
      final List<CashAccount> accounts = await listAccounts(companyId);
      for (final CashAccount account in accounts) {
        if (coveredAccounts.contains(account.id)) continue;
        result.add(
          TreasuryBalance(
            treasuryId: null,
            name: account.name,
            kind: 'account',
            cashAccountId: account.id,
            balance: balances[account.id] ?? 0,
          ),
        );
      }

      return result;
    } catch (e, s) {
      throw _unknown(e, s, 'getTreasuryBalances');
    }
  }

  @override
  Future<List<CashCategory>> listCategories(String companyId) async {
    try {
      return (await _remote.fetchCategories(companyId)).map(_mapCategory).toList();
    } catch (e, s) { throw _unknown(e, s, 'listCategories'); }
  }

  @override
  Future<CashOverview> getOverview(String companyId) async {
    try {
      final accounts = await listAccounts(companyId);
      if (accounts.isEmpty) return const CashOverview.empty();
      final txRows = await _remote.fetchAllTransactionsForBalance(companyId);
      final balances = <String, double>{};
      for (var row in txRows) {
        final accId = row['account_id'] as String;
        final dir = row['direction'] as String;
        final amt = _parseNum(row['amount']);
        balances[accId] = (balances[accId] ?? 0) + (dir == 'in' ? amt : -amt);
      }
      final result = [for (var a in accounts) CashAccountBalance(account: a, balance: balances[a.id] ?? 0)];
      return CashOverview(balances: result, totalBalance: result.fold(0, (s, b) => s + b.balance));
    } catch (e, s) { throw _unknown(e, s, 'getOverview'); }
  }

  double _parseNum(dynamic v) => v is num ? v.toDouble() : (double.tryParse(v?.toString() ?? '') ?? 0);

  @override
  Future<List<CashTransaction>> listTransactions({required String companyId, String? accountId, String? shiftId, DateTime? fromDate, DateTime? toDate, int limit = 100}) async {
    try {
      final rows = await _remote.fetchTransactions(companyId: companyId, accountId: accountId, shiftId: shiftId, fromDate: fromDate, toDate: toDate, limit: limit);
      final accounts = await listAccounts(companyId);
      final categories = await listCategories(companyId);
      final accNames = {for (var a in accounts) a.id: a.name};
      final accTypes = {for (var a in accounts) a.id: a.type};
      final catNames = {for (var c in categories) c.id: c.name};
      return [for (var r in rows) _mapTransaction(r, accountName: accNames[r['account_id']], accountType: accTypes[r['account_id']], categoryName: r['category_id'] == null ? null : catNames[r['category_id']])];
    } catch (e, s) { throw _unknown(e, s, 'listTransactions'); }
  }

  @override
  Future<CashTransaction> recordManualTransaction({required String companyId, required String accountId, String? branchId, String? categoryId, required CashDirection direction, required double amount, String? reference, String? notes, DateTime? transactionDate, String? counterpartCode}) async {
    if (amount <= 0) throw const CashException(type: CashFailureType.invalidInput, cause: 'Amount must be positive.');
    try {
      final row = await _remote.insertTransaction(companyId: companyId, accountId: accountId, branchId: branchId, categoryId: categoryId, direction: direction.value, amount: amount, sourceType: 'manual', reference: reference, notes: notes, transactionDate: transactionDate, counterpartCode: counterpartCode);
      final accounts = await listAccounts(companyId);
      final acc = accounts.cast<CashAccount?>().firstWhere((a) => a?.id == accountId, orElse: () => null);
      return _mapTransaction(row, accountName: acc?.name, accountType: acc?.type);
    } catch (e, s) { throw _unknown(e, s, 'recordManualTransaction'); }
  }

  @override
  Future<CashAccount> createAccount({required String companyId, required String name, required CashAccountType type}) async {
    try {
      return _mapAccount(await _remote.insertAccount(companyId: companyId, name: name.trim(), type: type.name));
    } catch (e, s) { throw _unknown(e, s, 'createAccount'); }
  }

  @override
  Future<CashCategory> createCategory({required String companyId, required String name, required CashCategoryKind kind}) async {
    try {
      return _mapCategory(await _remote.insertCategory(companyId: companyId, name: name.trim(), kind: kind.name));
    } catch (e, s) { throw _unknown(e, s, 'createCategory'); }
  }

  @override
  Future<Shift?> getActiveShift(String companyId, String userId) async {
    try {
      final row = await _remote.fetchActiveShift(companyId, userId);
      return row == null ? null : _mapShift(row);
    } catch (e, s) { throw _unknown(e, s, 'getActiveShift'); }
  }

  @override
  Future<List<Shift>> listShifts(String companyId, DateTime day) async {
    try {
      final DateTime start = DateTime(day.year, day.month, day.day);
      final rows = await _remote.fetchShiftsSince(companyId: companyId, since: start);
      return [for (final r in rows) _mapShift(r)];
    } catch (e, s) { throw _unknown(e, s, 'listShifts'); }
  }

  @override
  Future<List<Shift>> listOpenShifts(String companyId) async {
    try {
      final rows = await _remote.fetchOpenShifts(companyId: companyId);
      return [for (final r in rows) _mapShift(r)];
    } catch (e, s) { throw _unknown(e, s, 'listOpenShifts'); }
  }

  @override
  Future<Shift> getShiftById(String shiftId) async {
    try {
      return _mapShift(await _remote.fetchShiftById(shiftId));
    } catch (e, s) { throw _unknown(e, s, 'getShiftById'); }
  }

  @override
  Future<Shift> openShift({
    required String companyId,
    required String cashierId,
    required String userId,
    String? branchId,
    required double openingBalance,
  }) async {
    try {
      return _mapShift(await _remote.insertShift(
        companyId: companyId,
        cashierId: cashierId,
        userId: userId,
        branchId: branchId,
        openingBalance: openingBalance,
      ));
    } catch (e, s) { throw _unknown(e, s, 'openShift'); }
  }

  @override
  Future<Shift> closeShift({required String shiftId, required double countedCash, String? notes}) async {
    try {
      // The expected drawer and the variance are computed in one place, in the
      // database, so the number on the report is the number that was stored.
      return _mapShift(await _remote.closeShiftWithCount(
        shiftId: shiftId,
        countedCash: countedCash,
        notes: notes,
      ));
    } catch (e, s) { throw _unknown(e, s, 'closeShift'); }
  }

  static CashException _unknown(Object e, StackTrace s, String op) {
    final desc = e.toString().toLowerCase();
    final type = desc.contains('shift_required')
        ? CashFailureType.shiftRequired
        : (desc.contains('socket') || desc.contains('network') || desc.contains('timeout'))
            ? CashFailureType.network
            : CashFailureType.unknown;
    AppLogger.error('Cash unknown error "$op".', e, s);
    return CashException(type: type, cause: e, stackTrace: s);
  }
}
