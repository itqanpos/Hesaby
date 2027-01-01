// lib/features/cash/domain/entities/cash_report_entities.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import '../../../../core/time/app_clock.dart';

/// Preset periods for cash reports.
enum CashReportPeriodType {
  today,
  thisMonth,
  thisYear,
  all,
}

/// A concrete period with optional [from]/[to] bounds.
@immutable
class CashReportPeriod extends Equatable {
  const CashReportPeriod({required this.type, this.from, this.to});

  final CashReportPeriodType type;
  final DateTime? from;
  final DateTime? to;

  /// Builds a period anchored to today.
  factory CashReportPeriod.preset(CashReportPeriodType type) {
    final DateTime now = AppClock.now();
    switch (type) {
      case CashReportPeriodType.today:
        final DateTime start = DateTime(now.year, now.month, now.day);
        return CashReportPeriod(
          type: type,
          from: start,
          to: start.add(const Duration(days: 1)).subtract(
                const Duration(microseconds: 1),
              ),
        );
      case CashReportPeriodType.thisMonth:
        final DateTime start = DateTime(now.year, now.month, 1);
        final DateTime end = DateTime(now.year, now.month + 1, 1).subtract(
          const Duration(microseconds: 1),
        );
        return CashReportPeriod(type: type, from: start, to: end);
      case CashReportPeriodType.thisYear:
        final DateTime start = DateTime(now.year, 1, 1);
        final DateTime end = DateTime(now.year + 1, 1, 1).subtract(
          const Duration(microseconds: 1),
        );
        return CashReportPeriod(type: type, from: start, to: end);
      case CashReportPeriodType.all:
        return const CashReportPeriod(type: CashReportPeriodType.all);
    }
  }

  bool get isAll => type == CashReportPeriodType.all;

  String get label => switch (type) {
        CashReportPeriodType.today => 'اليوم',
        CashReportPeriodType.thisMonth => 'هذا الشهر',
        CashReportPeriodType.thisYear => 'هذا العام',
        CashReportPeriodType.all => 'كل الفترات',
      };

  @override
  List<Object?> get props => <Object?>[type, from, to];
}

/// Summary of the period's movement.
@immutable
class CashFlowSummary extends Equatable {
  const CashFlowSummary({
    required this.openingBalance,
    required this.totalIn,
    required this.totalOut,
    required this.transactionCount,
    this.cashIn = 0,
    this.cardIn = 0,
    this.cashOut = 0,
    this.cardOut = 0,
  });

  const CashFlowSummary.empty()
      : openingBalance = 0,
        totalIn = 0,
        totalOut = 0,
        transactionCount = 0,
        cashIn = 0,
        cardIn = 0,
        cashOut = 0,
        cardOut = 0;

  final double openingBalance;
  final double totalIn;
  final double totalOut;
  final int transactionCount;

  /// Detailed incoming by account type.
  final double cashIn;
  final double cardIn;

  /// Detailed outgoing by account type.
  final double cashOut;
  final double cardOut;

  double get netChange => totalIn - totalOut;
  double get closingBalance => openingBalance + netChange;

  @override
  List<Object?> get props => <Object?>[
        openingBalance,
        totalIn,
        totalOut,
        transactionCount,
        cashIn,
        cardIn,
        cashOut,
        cardOut,
      ];
}

/// One row in the "by category" breakdown.
@immutable
class CashCategoryBreakdown extends Equatable {
  const CashCategoryBreakdown({
    required this.categoryName,
    required this.totalIn,
    required this.totalOut,
    required this.count,
  });

  final String categoryName;
  final double totalIn;
  final double totalOut;
  final int count;

  double get netChange => totalIn - totalOut;
  double get total => totalIn + totalOut;

  @override
  List<Object?> get props =>
      <Object?>[categoryName, totalIn, totalOut, count];
}

/// One row in the "by account" breakdown.
@immutable
class CashAccountBreakdown extends Equatable {
  const CashAccountBreakdown({
    required this.accountId,
    required this.accountName,
    required this.totalIn,
    required this.totalOut,
    required this.count,
  });

  final String accountId;
  final String accountName;
  final double totalIn;
  final double totalOut;
  final int count;

  double get netChange => totalIn - totalOut;

  @override
  List<Object?> get props =>
      <Object?>[accountId, accountName, totalIn, totalOut, count];
}

/// هل الحركة دي عكس لبيع (استرداد)؟
///
/// السيرفر بيرجّع `is_reversal` لما الدالة تكون بتعرضه. لو العمود مش موجود
/// (نسخة أقدم من cash_report_breakdown)، بنستنتجها من الاتجاه: حركة خارجة
/// مصدرها بيع أو مرتجع بيع هي استرداد، ولازم ما تتجمعش مع «بيع نقدي».
bool bucketIsReversal({
  required Object? serverFlag,
  required bool isInflow,
  required String? sourceType,
}) {
  if (serverFlag is bool) return serverFlag;
  if (isInflow) return false;
  return sourceType == 'sale' || sourceType == 'sale_return';
}

/// One grouped row returned by the server for the report breakdowns.
///
/// Raw values only: the database keeps the money, the app keeps the Arabic
/// labels. [isReversal] is what lets the app label a reversal as a refund
/// instead of merging it into «بيع نقدي».
@immutable
class CashReportBucket extends Equatable {
  const CashReportBucket({
    required this.isAccount,
    required this.bucketId,
    required this.bucketName,
    required this.sourceType,
    required this.isReversal,
    required this.isInflow,
    required this.total,
    required this.count,
  });

  final bool isAccount;
  final String? bucketId;
  final String? bucketName;
  final String? sourceType;
  final bool isReversal;
  final bool isInflow;
  final double total;
  final int count;

  @override
  List<Object?> get props => <Object?>[
        isAccount,
        bucketId,
        bucketName,
        sourceType,
        isReversal,
        isInflow,
        total,
        count,
      ];
}

/// Everything the report page needs in one object.
@immutable
class CashReportBundle extends Equatable {
  const CashReportBundle({
    required this.period,
    required this.summary,
    required this.byCategory,
    required this.byAccount,
  });

  factory CashReportBundle.empty(CashReportPeriod period) => CashReportBundle(
        period: period,
        summary: const CashFlowSummary.empty(),
        byCategory: const <CashCategoryBreakdown>[],
        byAccount: const <CashAccountBreakdown>[],
      );

  final CashReportPeriod period;
  final CashFlowSummary summary;
  final List<CashCategoryBreakdown> byCategory;
  final List<CashAccountBreakdown> byAccount;

  @override
  List<Object?> get props =>
      <Object?>[period, summary, byCategory, byAccount];
}
