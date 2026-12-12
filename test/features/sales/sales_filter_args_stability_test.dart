// test/features/sales/sales_filter_args_stability_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/presentation/dialogs/sales_filter_sheet.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

/// The KPI providers are keyed by the filter's dates. When `toDate` returned
/// `DateTime.now()`, two calls in a row produced different instants, so every
/// rebuild built a new family key, the RPC refetched, the widget rebuilt, and
/// the card sat on «جارٍ التحميل…» forever while the request repeated. These
/// tests pin the range to whole days so the key is stable.
void main() {
  test('this month keeps the same range across calls', () {
    const SalesFilter filter = SalesFilter(dateFilter: SalesDateFilter.thisMonth);

    final DateTime? from1 = filter.fromDate;
    final DateTime? to1 = filter.toDate;
    // A rebuild happens milliseconds later.
    final DateTime? from2 = filter.fromDate;
    final DateTime? to2 = filter.toDate;

    expect(from2, from1);
    expect(to2, to1, reason: 'a moving key refetches the RPC on every build');
  });

  test('today, this week and this year are stable too', () {
    for (final SalesDateFilter f in <SalesDateFilter>[
      SalesDateFilter.today,
      SalesDateFilter.thisWeek,
      SalesDateFilter.thisYear,
    ]) {
      final SalesFilter filter = SalesFilter(dateFilter: f);
      expect(filter.toDate, filter.toDate, reason: '$f');
      expect(filter.fromDate, filter.fromDate, reason: '$f');
    }
  });

  test('the uncollected args compare equal when the filter did not change', () {
    const SalesFilter filter = SalesFilter(dateFilter: SalesDateFilter.thisMonth);
    SalesUncollectedArgs args() => SalesUncollectedArgs(
          companyId: 'company-1',
          branchId: 'branch-1',
          from: filter.fromDate,
          to: filter.toDate,
          search: '',
        );

    expect(args(), args());
  });
}
