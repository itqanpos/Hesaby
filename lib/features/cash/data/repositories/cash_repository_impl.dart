// lib/features/cash/data/repositories/cash_repository_impl.dart

import '../../../../core/utils/logger.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/entities/cash_report_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import '../datasources/cash_remote_datasource.dart';
import 'package:hesabi/core/utils/optional_string.dart';

class CashRepositoryImpl implements CashRepository {
  const CashRepositoryImpl(this._remote);
  final CashRemoteDataSource _remote;

  static String _requireString(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is String && v.isNotEmpty) return v;
    throw FormatException('Cash: missing or invalid "$k".');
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
    shiftId: optionalString(m, 'shift_id'), branchId: optionalString(m, 'branch_id'),
    categoryId: optionalString(m, 'category_id'), categoryName: categoryName,
    direction: CashDirection.fromString(m['direction'] as String?), amount: _requireDouble(m, 'amount'),
    sourceType: _requireString(m, 'source_type'), sourceId: optionalString(m, 'source_id'),
    reference: optionalString(m, 'reference'), notes: optionalString(m, 'notes'), transactionDate: _requireTimestamp(m, 'transaction_date'), createdAt: _optionalTimestamp(m, 'created_at'),
  );

  static Shift _mapShift(Map<String, dynamic> m) => Shift(
    id: _requireString(m, 'id'), companyId: _requireString(m, 'company_id'), cashierId: _requireString(m, 'cashier_id'),
    branchId: optionalString(m, 'branch_id'), openedAt: _requireTimestamp(m, 'opened_at'), closedAt: _optionalTimestamp(m, 'closed_at'),
    openingBalance: _requireDouble(m, 'opening_balance'), expectedClosingBalance: _optionalDouble(m, 'expected_closing_balance'),
    actualClosingBalance: _optionalDouble(m, 'actual_closing_balance'), difference: _optionalDouble(m, 'difference'),
    status: _requireString(m, 'status'), notes: optionalString(m, 'notes'),
    userId: optionalString(m, 'user_id'),
    businessDate: _optionalDate(m, 'business_date'),
    openingFloat: _optionalDouble(m, 'opening_float'),
    countedCash: _optionalDouble(m, 'counted_cash'),
    variance: _optionalDouble(m, 'variance'),
    // أعمدة 29 ديسمبر: الشركات اللي لسه ما اتنفذتش عليها الميجريشن بترجع
    // null، والافتراضي «قفل بإيد» = نفس السلوك القديم.
    closeReason: optionalString(m, 'close_reason') ?? 'manual',
    countedLate: m['counted_late'] == true,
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
      // الخمسة دول مستقلين عن بعض: بيتنفذوا مع بعض مش ورا بعض.
      //
      // قبل كده كانوا ٦ استعلامات متتالية (الخزائن، المندوبين، الحركات،
      // الحسابات، الورديات المفتوحة، والخزائن **تاني** جوه `_openFloats`)،
      // وكل واحد ~١٩٠ مللي على بيانات الشركة الحقيقية — فزمن البيانات كان
      // بيجمعهم. الخزائن بقت بتتقرا مرة واحدة وبتتبعت لـ`_openFloats`.
      final (
        List<Map<String, dynamic>> treasuryRows,
        List<Map<String, dynamic>> repRows,
        List<Map<String, dynamic>> txRows,
        List<CashAccount> accounts,
        List<Map<String, dynamic>> openShiftRows,
      ) = await (
        _remote.fetchTreasuries(companyId),
        _remote.fetchSalesReps(companyId),
        _remote.fetchAllTransactionsForBalance(companyId),
        listAccounts(companyId),
        // فشل قراءة الافتتاحيات مش سبب كافي إن شاشة الخزنة تفشل: الرصيد
        // يرجع للدفتر بس، زي قبل الإصلاح بالحرف.
        _remote.fetchOpenShifts(companyId: companyId).catchError(
          (Object e) {
            AppLogger.warning('openFloats failed: $e');
            return const <Map<String, dynamic>>[];
          },
        ),
      ).wait;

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

      final _OpenFloats openFloats =
          _openFloats(txRows, openShiftRows, treasuryRows);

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
                ? (balances[cashAccountId] ?? 0) +
                      openFloats.account(cashAccountId)
                : (id is String
                      ? (treasuryBalances[id] ?? 0) + openFloats.treasury(id)
                      : 0),
            salesRepName: repId is String ? repNames[repId] : null,
            branchId: row['branch_id'] as String?,
          ),
        );
      }

      // حساب نقدي من غير خزنة: الفلوس موجودة، فما ينفعش تختفي من الإجمالي.
      for (final CashAccount account in accounts) {
        if (coveredAccounts.contains(account.id)) continue;
        result.add(
          TreasuryBalance(
            treasuryId: null,
            name: account.name,
            kind: 'account',
            cashAccountId: account.id,
            balance: (balances[account.id] ?? 0) +
                openFloats.account(account.id),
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
      // نفس قاعدة `getTreasuryBalances`: الحسابات والحركات والورديات
      // والخزائن مستقليين، فبيتجابوا مع بعض بدل ٥ استعلامات ورا بعض.
      final (
        List<CashAccount> accounts,
        List<Map<String, dynamic>> txRows,
        List<Map<String, dynamic>> openShiftRows,
        List<Map<String, dynamic>> treasuryRows,
      ) = await (
        listAccounts(companyId),
        _remote.fetchAllTransactionsForBalance(companyId),
        _remote.fetchOpenShifts(companyId: companyId).catchError(
          (Object e) {
            AppLogger.warning('openFloats failed: $e');
            return const <Map<String, dynamic>>[];
          },
        ),
        _remote.fetchTreasuries(companyId),
      ).wait;
      if (accounts.isEmpty) return const CashOverview.empty();
      final balances = <String, double>{};
      for (var row in txRows) {
        final accId = row['account_id'] as String;
        final dir = row['direction'] as String;
        final amt = _parseNum(row['amount']);
        balances[accId] = (balances[accId] ?? 0) + (dir == 'in' ? amt : -amt);
      }
      final _OpenFloats openFloats =
          _openFloats(txRows, openShiftRows, treasuryRows);
      final result = [
        for (var a in accounts)
          CashAccountBalance(
            account: a,
            balance: (balances[a.id] ?? 0) + openFloats.account(a.id),
          ),
      ];
      return CashOverview(balances: result, totalBalance: result.fold(0, (s, b) => s + b.balance));
    } catch (e, s) { throw _unknown(e, s, 'getOverview'); }
  }

  /// افتتاحيات الورديات المفتوحة اللي **مش مسجّلة في الدفتر**، موزّعة على
  /// الحساب والخزنة اللي حركات الوردية نفسها بتقع عليهم.
  ///
  /// الافتتاحي إقرار بمكان الفلوس، مش إيداع (#214): الفلوس كانت في الخزنة
  /// وانتقلت للدرج، فمفيش حركة في الدفتر. يعني رصيد الدفتر لوحده بيقول
  /// صفر والدرج فيه فلوس — وده اللي كان بيقفل حارس الصرف على «المتاح:
  /// 0.00» ويمنع الشراء النقدي والمرتجع.
  ///
  /// **الشرط الحاكم (٢٥ ديسمبر): الخزنة/الحساب مالهاش أي حركة خالص.** لو
  /// عليه أي حركة، الفلوس في الدفتر خلاص والافتتاحي إقرار بمكانها — إضافته
  /// تاني بتعدّ نفس الفلوس مرتين. اللي كشفه: QA Load Test، ٣ ورديات مفتوحة
  /// على حساب فيه 3,242، فالافتتاحيات (5,136) اتضافت فوق الدفتر والإجمالي
  /// طلع 8,508 بدل 3,372. وأي وردية تانية في نفس الشركة فلوسها أصلًا جوه
  /// الحساب، فممنوع تتضاف مهما كان.
  ///
  /// والوردية اللي ليها حركة `shift_opening` في الدفتر (202612253500، أو داتا
  /// قديمة من قبل #214) بتتخطى عشان مايتعدش مرتين.
  ///
  /// الثغرة المعروفة والمقبولة: شركة وردياتها المفتوحة قديمة وفلوسها مش في
  /// الدفتر هيبان درجها بالدفتر (ممكن صفر). قفلها محتاج backfill لحركة
  /// `shift_opening` للورديات المفتوحة — صفوف قديمة، ومحمد قرر إنها ماتلمسش
  /// (٢٥ ديسمبر).
  /// الافتتاحيات من صفوف جاهزة: الورديات المفتوحة والخزائن بتتقروا مع باقي
  /// استعلامات `getTreasuryBalances` مرة واحدة، مش استعلامين ورا التانيين
  /// جوّه الدالة دي.
  _OpenFloats _openFloats(
    List<Map<String, dynamic>> txRows,
    List<Map<String, dynamic>> shifts,
    List<Map<String, dynamic>> treasuryRows,
  ) {
    if (shifts.isEmpty) return const _OpenFloats.none();

    final Set<String> posted = <String>{
      for (final Map<String, dynamic> row in txRows)
        if ((row['source_type'] as String?) == 'shift_opening' &&
            row['shift_id'] is String)
          row['shift_id'] as String,
    };

    // أي حركة على الحساب أو الخزنة = الفلوس مسجّلة في الدفتر.
    final Set<String> accountsWithMovements = <String>{
      for (final Map<String, dynamic> row in txRows)
        if (row['account_id'] is String) row['account_id'] as String,
    };
    final Set<String> treasuriesWithMovements = <String>{
      for (final Map<String, dynamic> row in txRows)
        if (row['treasury_id'] is String) row['treasury_id'] as String,
    };

    final Map<String, Map<String, dynamic>> treasuryById =
        <String, Map<String, dynamic>>{
      for (final Map<String, dynamic> t in treasuryRows)
        if (t['id'] is String) t['id'] as String: t,
    };

    String? mainTreasuryFor(Object? branchId) {
      Map<String, dynamic>? firstMain;
      for (final Map<String, dynamic> t in treasuryRows) {
        if ((t['kind'] as String?) != 'main') continue;
        firstMain ??= t;
        if (branchId is String && t['branch_id'] == branchId) {
          return t['id'] as String?;
        }
      }
      return firstMain?['id'] as String?;
    }

    final Map<String, double> byAccount = <String, double>{};
    final Map<String, double> byTreasury = <String, double>{};

    for (final Map<String, dynamic> shift in shifts) {
      final Object? id = shift['id'];
      if (id is! String || posted.contains(id)) continue;

      final double amount = shift['opening_float'] != null
          ? _parseNum(shift['opening_float'])
          : _parseNum(shift['opening_balance']);
      if (amount <= 0) continue;

      // الافتتاحي بيتحسب على **درج الفرع**، مش على أول حساب لمسته الوردية.
      // وردية افتتاحيتها 60 سجّلت تحويل عهدة، فالحركة كانت على حساب العهدة —
      // والافتتاحي راح معاها، فعهد المندوبين طلع 190 = 130 + 60 والدرج ناقص
      // 60 (QA Load Test، ٢٥ ديسمبر). الدرج الأول، وحركات الوردية fallback
      // بس لما الفرع مالوش خزنة رئيسية.
      String? movementTreasuryId;
      String? movementAccountId;
      for (final Map<String, dynamic> row in txRows) {
        if (row['shift_id'] != id) continue;
        if (movementTreasuryId == null && row['treasury_id'] is String) {
          movementTreasuryId = row['treasury_id'] as String;
        }
        if (movementAccountId == null && row['account_id'] is String) {
          movementAccountId = row['account_id'] as String;
        }
      }

      String? treasuryId = mainTreasuryFor(shift['branch_id']);
      String? accountId;
      if (treasuryId != null) {
        final Object? acc = treasuryById[treasuryId]?['cash_account_id'];
        if (acc is String) accountId = acc;
      }
      treasuryId ??= movementTreasuryId;
      accountId ??= movementAccountId;

      // الخزنة/الحساب اللي عليه حركة: الافتتاحي إقرار بمكان الفلوس مش إيداع،
      // فإضافته هنا بتعدّ نفس الفلوس مرتين. الافتتاحي بيتضاف بس للخزنة اللي
      // لسه فاضية تمامًا (فلوس ظهرت في الدرج من غير أي صف في الدفتر).
      final bool alreadyInLedger = accountId != null
          ? accountsWithMovements.contains(accountId)
          : (treasuryId != null &&
              treasuriesWithMovements.contains(treasuryId));
      if (alreadyInLedger) continue;

      if (treasuryId != null) {
        byTreasury[treasuryId] = (byTreasury[treasuryId] ?? 0) + amount;
      }
      if (accountId != null) {
        byAccount[accountId] = (byAccount[accountId] ?? 0) + amount;
      }
    }

    return _OpenFloats(byAccount: byAccount, byTreasury: byTreasury);
  }

  double _parseNum(dynamic v) => v is num ? v.toDouble() : (double.tryParse(v?.toString() ?? '') ?? 0);

  @override
  Future<List<CashTransaction>> listTransactionsForShifts({
    required String companyId,
    required List<String> shiftIds,
    int limit = 10000,
  }) async {
    if (shiftIds.isEmpty) return const <CashTransaction>[];
    try {
      // الحركات والحسابات مع بعض: `computeShiftTotals` بيفرّق بين نقدي
      // وبطاقة من **نوع الحساب**، فمن غير قراءة الحسابات كل حركة كانت
      // هتتحسب «أخرى» والمتوقع يطلع غلط. التصنيفات مش محتاجة هنا خالص.
      final (
        List<Map<String, dynamic>> rows,
        List<CashAccount> accounts,
      ) = await (
        _remote.fetchTransactionsForShifts(
          companyId: companyId,
          shiftIds: shiftIds,
          limit: limit,
        ),
        listAccounts(companyId),
      ).wait;
      final Map<String, CashAccount> byId = <String, CashAccount>{
        for (final CashAccount a in accounts) a.id: a,
      };
      return <CashTransaction>[
        for (final Map<String, dynamic> row in rows)
          _mapTransaction(
            row,
            accountName: byId[row['account_id']]?.name,
            accountType: byId[row['account_id']]?.type,
          ),
      ];
    } catch (e, s) {
      throw _unknown(e, s, 'listTransactionsForShifts');
    }
  }

  @override
  Future<List<CashTransaction>> listTransactions({required String companyId, String? accountId, String? shiftId, DateTime? fromDate, DateTime? toDate, int limit = 100}) async {
    try {
      // التلاتة مستقليين: الحركات والأسماء والتصنيفات بتتجاب مع بعض.
      final (
        List<Map<String, dynamic>> rows,
        List<CashAccount> accounts,
        List<CashCategory> categories,
      ) = await (
        _remote.fetchTransactions(companyId: companyId, accountId: accountId, shiftId: shiftId, fromDate: fromDate, toDate: toDate, limit: limit),
        listAccounts(companyId),
        listCategories(companyId),
      ).wait;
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

  @override
  Future<int> closeStaleShifts(String companyId) async {
    try {
      return await _remote.closeStaleShifts(companyId);
    } catch (e, s) { throw _unknown(e, s, 'closeStaleShifts'); }
  }

  @override
  Future<Shift> openShiftAuto({required String companyId, String? branchId}) async {
    try {
      return _mapShift(await _remote.openShiftAuto(
        companyId: companyId,
        branchId: branchId,
      ));
    } catch (e, s) { throw _unknown(e, s, 'openShiftAuto'); }
  }

  @override
  Future<Shift> recordLateShiftCount({
    required String shiftId,
    required double countedCash,
  }) async {
    try {
      return _mapShift(await _remote.recordLateShiftCount(
        shiftId: shiftId,
        countedCash: countedCash,
      ));
    } catch (e, s) { throw _unknown(e, s, 'recordLateShiftCount'); }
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

/// افتتاحيات الورديات المفتوحة: بالمبلغ، على الحساب وعلى الخزنة.
class _OpenFloats {
  const _OpenFloats({required this.byAccount, required this.byTreasury});
  const _OpenFloats.none()
      : byAccount = const <String, double>{},
        byTreasury = const <String, double>{};

  final Map<String, double> byAccount;
  final Map<String, double> byTreasury;

  double account(String? id) => id == null ? 0 : (byAccount[id] ?? 0);
  double treasury(String? id) => id == null ? 0 : (byTreasury[id] ?? 0);
}
