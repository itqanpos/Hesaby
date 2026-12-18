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

/// Confirmed-purchase, payment and purchase-return totals for one supplier.
///
/// [purchased] sums confirmed purchases only; drafts and cancelled rows do
/// not affect a supplier's running balance. [returned] sums confirmed
/// purchase returns, which lower the debt the same way a payment does: the
/// goods are back with the supplier whether the refund was cash or a credit.
@immutable
class SupplierTotals extends Equatable {
  const SupplierTotals({
    required this.purchased,
    required this.paid,
    this.returned = 0,
    this.purchaseCount = 0,
  });

  const SupplierTotals.zero()
      : purchased = 0,
        paid = 0,
        returned = 0,
        purchaseCount = 0;

  final double purchased;
  final double paid;

  /// Confirmed purchase returns for this supplier.
  final double returned;

  /// عدد فواتير الشراء المؤكدة — تقرير الموردين بيعرضه.
  final int purchaseCount;

  /// `purchased - paid - returned`.
  ///
  /// `suppliers` has no balance column: this arithmetic is the balance, so a
  /// missing term shows up as a supplier we appear to owe more than we do.
  double get balance => purchased - paid - returned;

  @override
  List<Object?> get props =>
      <Object?>[purchased, paid, returned, purchaseCount];
}
