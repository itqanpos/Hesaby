// lib/features/cash/domain/repositories/cash_repository.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import '../entities/cash_entities.dart';
import '../entities/cash_report_entities.dart';

enum CashFailureType {
  network, unauthorized, notFound, invalidInput, invalidResponse, shiftRequired, unknown,
}

@immutable
class CashException extends Equatable implements Exception {
  const CashException({required this.type, this.cause, this.stackTrace});
  final CashFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;
  @override
  List<Object?> get props => <Object?>[type];
  @override
  String toString() => 'CashException(type: ${type.name})';
}

abstract interface class CashRepository {
  Future<List<CashAccount>> listAccounts(String companyId);
  Future<List<CashCategory>> listCategories(String companyId);
  Future<CashOverview> getOverview(String companyId);

  /// أرصدة الخزائن (`treasuries`) بما فيها عهد المندوبين.
  ///
  /// الرصيد = مجموع حركات حساب الخزنة (وارد − منصرف) من أول يوم، والرصيد
  /// الافتتاحي داخل فيه لأنه حركة `source_type='opening'`.
  Future<List<TreasuryBalance>> getTreasuryBalances(String companyId);
  Future<List<CashTransaction>> listTransactions({
    required String companyId,
    String? accountId,
    String? shiftId,
    DateTime? fromDate,
    DateTime? toDate,
    int limit = 100,
  });

  /// حركات عدة ورديات في استعلام واحد.
  ///
  /// شاشة الورديات كانت بتعمل استعلام لكل وردية مفتوحة (٣ ورديات = ٣
  /// استعلامات، وكل واحد بيقرا الحسابات والتصنيفات كمان). هنا استعلام واحد
  /// للحركات + قراءة حسابات واحدة، والتصنيفات مش محتاجة أصلًا.
  Future<List<CashTransaction>> listTransactionsForShifts({
    required String companyId,
    required List<String> shiftIds,
    int limit = 10000,
  });
  /// The period figures for the cash report, computed in the database.
  ///
  /// The screen used to load at most 20,000 movements (newest first) and add
  /// them up, so past that the opening balance — which is built from the oldest
  /// movements — silently described a shorter history.
  Future<CashFlowSummary> cashReportTotals({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  });

  /// The grouped rows behind the by-category and by-account tables.
  Future<List<CashReportBucket>> cashReportBreakdown({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  });

  Future<CashTransaction> recordManualTransaction({
    required String companyId,
    required String accountId,
    String? branchId,
    String? categoryId,
    required CashDirection direction,
    required double amount,
    String? reference,
    String? notes,
    DateTime? transactionDate,
    String? counterpartCode,
  });
  Future<CashAccount> createAccount({
    required String companyId,
    required String name,
    required CashAccountType type,
  });
  Future<CashCategory> createCategory({
    required String companyId,
    required String name,
    required CashCategoryKind kind,
  });

  Future<Shift?> getActiveShift(String companyId, String userId);

  /// Every shift of one working day, open and closed, newest first.
  Future<List<Shift>> listShifts(String companyId, DateTime day);

  /// Every shift still open in the company, including drawers left open on an
  /// earlier day. `listShifts` starts at midnight and cannot see those.
  Future<List<Shift>> listOpenShifts(String companyId);
  Future<Shift> getShiftById(String shiftId);
  Future<Shift> openShift({
    required String companyId,
    required String cashierId,
    required String userId,
    String? branchId,
    required double openingBalance,
  });
  /// «القفل الإجباري»: بيقفل كل وردية مفتوحة من يوم سابق في الشركة لو
  /// الإعداد شغال، وبيرجع عدد الورديات اللي اتقفلت.
  Future<int> closeStaleShifts(String companyId);

  /// «الفتح التلقائي»: بيفتح وردية النهاردة بالرصيد الموجود في الدرج، أو
  /// بيرجع المفتوحة لو موجودة.
  Future<Shift> openShiftAuto({required String companyId, String? branchId});

  /// بيسجّل المعدود بعد قفل إجباري من غير جرد. الفرق بيتحسب على نفس الوردية.
  Future<Shift> recordLateShiftCount({
    required String shiftId,
    required double countedCash,
  });

  /// Closes a shift with the cash the person counted. The database stores the
  /// variance against the expected drawer; nothing is auto-closed.
  Future<Shift> closeShift({
    required String shiftId,
    required double countedCash,
    String? notes,
  });
}
