// lib/features/targets/domain/entities/rep_target_info.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// One month of a rep's sales, as returned by `get_rep_targets_commissions`.
@immutable
class RepMonthlyPerformance extends Equatable {
  const RepMonthlyPerformance({
    required this.month,
    required this.grossSales,
    required this.returns,
    required this.netSales,
    required this.invoices,
  });

  /// `YYYY-MM`, as the RPC sends it.
  final String month;
  final double grossSales;
  final double returns;
  final double netSales;
  final int invoices;

  factory RepMonthlyPerformance.fromMap(Map<String, dynamic> m) {
    return RepMonthlyPerformance(
      month: (m['month'] as String?) ?? '',
      grossSales: (m['gross_sales'] as num?)?.toDouble() ?? 0,
      returns: (m['returns'] as num?)?.toDouble() ?? 0,
      netSales: (m['net_sales'] as num?)?.toDouble() ?? 0,
      invoices: (m['invoices'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => <Object?>[
    month,
    grossSales,
    returns,
    netSales,
    invoices,
  ];
}

/// A rep's monthly target, commission rate and month-to-date performance.
///
/// Read-only: nothing here is editable from the app.
@immutable
class RepTargetInfo extends Equatable {
  const RepTargetInfo({
    required this.target,
    required this.commissionRate,
    required this.currentMonth,
    required this.currentGrossSales,
    required this.currentReturns,
    required this.currentNetSales,
    required this.currentInvoices,
    required this.daysInMonth,
    required this.daysElapsed,
    required this.monthlyHistory,
  });

  final double target;

  /// Percentage, e.g. `2.5` means 2.5%.
  final double commissionRate;
  final String currentMonth;
  final double currentGrossSales;
  final double currentReturns;
  final double currentNetSales;
  final int currentInvoices;
  final int daysInMonth;
  final int daysElapsed;
  final List<RepMonthlyPerformance> monthlyHistory;

  factory RepTargetInfo.fromMap(Map<String, dynamic> m) {
    final List<dynamic> history =
        (m['monthly_history'] as List<dynamic>?) ?? <dynamic>[];
    return RepTargetInfo(
      target: (m['target'] as num?)?.toDouble() ?? 0,
      commissionRate: (m['commission_rate'] as num?)?.toDouble() ?? 0,
      currentMonth: (m['current_month'] as String?) ?? '',
      currentGrossSales: (m['current_gross_sales'] as num?)?.toDouble() ?? 0,
      currentReturns: (m['current_returns'] as num?)?.toDouble() ?? 0,
      currentNetSales: (m['current_net_sales'] as num?)?.toDouble() ?? 0,
      currentInvoices: (m['current_invoices'] as num?)?.toInt() ?? 0,
      daysInMonth: (m['days_in_month'] as num?)?.toInt() ?? 0,
      daysElapsed: (m['days_elapsed'] as num?)?.toInt() ?? 0,
      monthlyHistory: history
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> e) =>
                RepMonthlyPerformance.fromMap(e.cast<String, dynamic>()),
          )
          .toList(growable: false),
    );
  }

  bool get hasTarget => target > 0;

  /// 0..1, clamped so the bar never overflows.
  double get progress =>
      hasTarget ? (currentNetSales / target).clamp(0.0, 1.0) : 0.0;

  double get progressPercent => progress * 100;

  double get remaining =>
      hasTarget ? (target - currentNetSales).clamp(0.0, double.infinity) : 0.0;

  bool get achieved => hasTarget && currentNetSales >= target;

  int get daysRemaining => (daysInMonth - daysElapsed).clamp(0, daysInMonth);

  /// What the rep still needs to sell per remaining day.
  double get dailyTarget => daysRemaining > 0 ? remaining / daysRemaining : 0;

  double get commissionAmount => currentNetSales * (commissionRate / 100);

  @override
  List<Object?> get props => <Object?>[
    target,
    commissionRate,
    currentMonth,
    currentGrossSales,
    currentReturns,
    currentNetSales,
    currentInvoices,
    daysInMonth,
    daysElapsed,
    monthlyHistory,
  ];
}
