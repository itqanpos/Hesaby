// lib/features/suppliers/domain/entities/supplier_stats.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// Counters shown in the suppliers KPI row.
@immutable
class SupplierCountSummary extends Equatable {
  const SupplierCountSummary({
    required this.total,
    required this.active,
    required this.inactive,
  });

  const SupplierCountSummary.zero()
      : total = 0,
        active = 0,
        inactive = 0;

  final int total;
  final int active;
  final int inactive;

  @override
  List<Object?> get props => <Object?>[total, active, inactive];
}

/// Confirmed-purchase and payment totals for one supplier.
///
/// [purchased] sums confirmed purchases only; drafts and cancelled rows do
/// not affect a supplier's running balance.
@immutable
class SupplierTotals extends Equatable {
  const SupplierTotals({
    required this.purchased,
    required this.paid,
    this.returned = 0,
  });

  const SupplierTotals.zero()
      : purchased = 0,
        paid = 0,
        returned = 0;

  final double purchased;
  final double paid;

  /// قيمة مرتجعات الشراء المؤكدة. بترجّع للمورد جزء من اللي علينا.
  final double returned;

  /// اللي علينا للمورد: المشتريات − الدفعات − المرتجعات.
  double get balance => purchased - paid - returned;

  @override
  List<Object?> get props => <Object?>[purchased, paid, returned];
}
