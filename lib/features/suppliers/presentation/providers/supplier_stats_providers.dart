// lib/features/suppliers/presentation/providers/supplier_stats_providers.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../domain/entities/supplier_stats.dart';
import '../../domain/repositories/supplier_repository.dart';
import 'supplier_providers.dart';

// ============================================================================
// KPI counts
// ============================================================================

/// Immutable counters for the suppliers KPI row.
@immutable
class SupplierCounts extends Equatable {
  const SupplierCounts({
    required this.total,
    required this.active,
    required this.inactive,
  });

  const SupplierCounts.zero()
      : total = 0,
        active = 0,
        inactive = 0;

  final int total;
  final int active;
  final int inactive;

  @override
  List<Object?> get props => <Object?>[total, active, inactive];
}

/// Counts suppliers of the current company.
///
/// Read through [SupplierRepository.loadCounts]; a failure is logged and
/// reported as zero counters, which is what the KPI row already showed when
/// the query failed.
final FutureProvider<SupplierCounts> supplierCountsProvider =
    FutureProvider<SupplierCounts>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    return const SupplierCounts.zero();
  }

  try {
    final SupplierCountSummary summary =
        await ref.read(supplierRepositoryProvider).loadCounts(companyId);
    return SupplierCounts(
      total: summary.total,
      active: summary.active,
      inactive: summary.inactive,
    );
  } on SupplierException catch (error, stackTrace) {
    AppLogger.error('Failed to load supplier counts', error, stackTrace);
    return const SupplierCounts.zero();
  }
});

// ============================================================================
// Per-supplier balance
// ============================================================================

/// Per-supplier financial snapshot.
///
/// [balance] is **positive** when we owe the supplier (liability — a
/// purchase was confirmed but not fully paid), and **negative** when the
/// supplier owes us (advance paid beyond what we bought).
@immutable
class SupplierBalance extends Equatable {
  const SupplierBalance({
    required this.supplierId,
    required this.totalPurchased,
    required this.totalPaid,
    this.totalReturned = 0,
    this.purchaseCount = 0,
  });

  const SupplierBalance.zero({required this.supplierId})
      : totalPurchased = 0,
        totalPaid = 0,
        totalReturned = 0,
        purchaseCount = 0;

  final String supplierId;

  /// Sum of confirmed purchases for this supplier.
  final double totalPurchased;

  /// Sum of payments made to this supplier.
  final double totalPaid;

  /// Sum of confirmed purchase returns for this supplier.
  final double totalReturned;

  /// عدد فواتير الشراء المؤكدة.
  final int purchaseCount;

  /// `totalPurchased - totalPaid - totalReturned`.
  double get balance => totalPurchased - totalPaid - totalReturned;

  bool get hasActivity =>
      totalPurchased > 0 || totalPaid > 0 || totalReturned > 0;
  bool get isSettled => balance == 0;
  bool get isOwedToSupplier => balance > 0;
  bool get isAdvanceToSupplier => balance < 0;

  @override
  List<Object?> get props =>
      <Object?>[
        supplierId,
        totalPurchased,
        totalPaid,
        totalReturned,
        purchaseCount
      ];
}

/// Provides a map of `supplierId → SupplierBalance` for the current
/// company.
///
/// Read through [SupplierRepository.loadBalances]; a failure is logged and
/// reported as an empty map, which is what the list already showed when the
/// query failed.
final FutureProvider<Map<String, SupplierBalance>> supplierBalancesProvider =
    FutureProvider<Map<String, SupplierBalance>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    return const <String, SupplierBalance>{};
  }

  try {
    final Map<String, SupplierTotals> totals =
        await ref.read(supplierRepositoryProvider).loadBalances(companyId);
    return <String, SupplierBalance>{
      for (final MapEntry<String, SupplierTotals> entry in totals.entries)
        entry.key: SupplierBalance(
          supplierId: entry.key,
          totalPurchased: entry.value.purchased,
          totalPaid: entry.value.paid,
          totalReturned: entry.value.returned,
          purchaseCount: entry.value.purchaseCount,
        ),
    };
  } on SupplierException catch (error, stackTrace) {
    AppLogger.error('Failed to load supplier balances', error, stackTrace);
    return const <String, SupplierBalance>{};
  }
});

/// Returns the balance of a single supplier, computed from
/// [supplierBalancesProvider] to avoid an extra round-trip.
final ProviderFamily<SupplierBalance, String> supplierBalanceProvider =
    Provider.family<SupplierBalance, String>((ref, String supplierId) {
  final Map<String, SupplierBalance> map =
      ref.watch(supplierBalancesProvider).valueOrNull ??
          const <String, SupplierBalance>{};
  return map[supplierId] ??
      SupplierBalance.zero(supplierId: supplierId);
});
