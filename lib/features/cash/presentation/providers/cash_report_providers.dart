// lib/features/cash/presentation/providers/cash_report_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../domain/entities/cash_report_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import 'cash_providers.dart';

// ---------------------------------------------------------------------------
// Period selection
// ---------------------------------------------------------------------------

/// Selected period for cash reports. Defaults to "this month".
class CashReportPeriodNotifier extends Notifier<CashReportPeriod> {
  @override
  CashReportPeriod build() =>
      CashReportPeriod.preset(CashReportPeriodType.thisMonth);

  void setType(CashReportPeriodType type) {
    state = CashReportPeriod.preset(type);
  }

  void setCustom(DateTime from, DateTime to) {
    state = CashReportPeriod(
      type: CashReportPeriodType.thisMonth,
      from: from,
      to: to,
    );
  }
}

final NotifierProvider<CashReportPeriodNotifier, CashReportPeriod>
    cashReportPeriodProvider =
    NotifierProvider<CashReportPeriodNotifier, CashReportPeriod>(
  CashReportPeriodNotifier.new,
);

// ---------------------------------------------------------------------------
// Report computation
// ---------------------------------------------------------------------------

class CashReportsNotifier extends AsyncNotifier<CashReportBundle> {
  @override
  Future<CashReportBundle> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    final CashReportPeriod period = ref.watch(cashReportPeriodProvider);

    if (companyId == null) {
      return CashReportBundle.empty(period);
    }

    // The figures come from the database for the whole period. The screen used
    // to load at most 20,000 movements, newest first, and add them up — so the
    // opening balance, which is built from the oldest movements, was the first
    // number to go wrong.
    final CashRepository repository = ref.read(cashRepositoryProvider);
    final CashFlowSummary summary = await repository.cashReportTotals(
      companyId: companyId,
      fromDate: period.from,
      toDate: period.to,
    );
    final List<CashReportBucket> buckets = await repository.cashReportBreakdown(
      companyId: companyId,
      fromDate: period.from,
      toDate: period.to,
    );

    return CashReportBundle(
      period: period,
      summary: summary,
      byCategory: _categoryRows(buckets),
      byAccount: _accountRows(buckets),
    );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  /// Folds the server's grouped rows into the category table, keeping the
  /// Arabic labels in the app: the database returns raw category/source values.
  static List<CashCategoryBreakdown> _categoryRows(
    List<CashReportBucket> buckets,
  ) {
    final Map<String, _CatAcc> acc = <String, _CatAcc>{};
    for (final CashReportBucket b in buckets) {
      if (b.isAccount) continue;
      final String label = labelForBucket(b);
      final _CatAcc row = acc.putIfAbsent(label, () => _CatAcc());
      if (b.isInflow) {
        row.inflow += b.total;
      } else {
        row.outflow += b.total;
      }
      row.count += b.count;
    }
    final List<CashCategoryBreakdown> rows = acc.entries
        .map((MapEntry<String, _CatAcc> e) => CashCategoryBreakdown(
              categoryName: e.key,
              totalIn: e.value.inflow,
              totalOut: e.value.outflow,
              count: e.value.count,
            ))
        .toList(growable: false);
    rows.sort((CashCategoryBreakdown a, CashCategoryBreakdown b) =>
        b.total.compareTo(a.total));
    return rows;
  }

  static List<CashAccountBreakdown> _accountRows(
    List<CashReportBucket> buckets,
  ) {
    final Map<String, _AccAcc> acc = <String, _AccAcc>{};
    for (final CashReportBucket b in buckets) {
      if (!b.isAccount) continue;
      final String key = b.bucketId ?? '—';
      final _AccAcc row =
          acc.putIfAbsent(key, () => _AccAcc(name: b.bucketName ?? '—'));
      if (b.isInflow) {
        row.inflow += b.total;
      } else {
        row.outflow += b.total;
      }
      row.count += b.count;
    }
    return acc.entries
        .map((MapEntry<String, _AccAcc> e) => CashAccountBreakdown(
              accountId: e.key,
              accountName: e.value.name,
              totalIn: e.value.inflow,
              totalOut: e.value.outflow,
              count: e.value.count,
            ))
        .toList(growable: false);
  }
}

/// The Arabic label for a grouped row. A reversal is a refund, not another
/// sale, so it must not merge into «بيع نقدي».
String labelForBucket(CashReportBucket b) {
  if (b.isReversal) {
    return switch (b.sourceType) {
      'sale' => 'استرداد نقدي — إلغاء فاتورة',
      'sale_return' => 'استرداد نقدي — إلغاء مرتجع',
      _ => 'استرداد نقدي',
    };
  }
  final String? category = b.bucketName;
  if (category != null && category.trim().isNotEmpty) return category;

  return switch (b.sourceType) {
    'sale' => 'بيع نقدي',
    'sale_return' => 'مرتجع بيع',
    'purchase' => 'مشتريات',
    'purchase_return' => 'مرتجع مشتريات',
    'expense' => 'مصروف',
    'salary' => 'راتب',
    'advance' => 'سلفة',
    'manual' => 'حركة يدوية',
    _ => 'حركات أخرى',
  };
}

final AsyncNotifierProvider<CashReportsNotifier, CashReportBundle>
    cashReportsProvider =
    AsyncNotifierProvider<CashReportsNotifier, CashReportBundle>(
  CashReportsNotifier.new,
);

class _CatAcc {
  double inflow = 0;
  double outflow = 0;
  int count = 0;
}

class _AccAcc {
  _AccAcc({required this.name});

  final String name;
  double inflow = 0;
  double outflow = 0;
  int count = 0;
}

