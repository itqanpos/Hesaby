import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/dashboard/data/dashboard_repository.dart';
import 'package:hesabi/features/dashboard/domain/entities/dashboard_models.dart';
import 'package:hesabi/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

/// الغرض: إثبات إن سحب الداشبورد بيتنفذ **مرة واحدة** مهما كان عدد المزوّدات
/// الجانبية اللي بتخلص تحميلها بعده.
///
/// قبل الإصلاح كان `dashboardDataProvider` بيعمل `watch` على ستة مزوّدات،
/// وكل واحد بيعدي من «بيحمّل» لـ«داتا» بيعيد تشغيل السحب: ٧ تنفيذات، وكل
/// تنفيذ ٤ طلبات على `sales` = ٢٨ طلب (اللي اتقاس على الإنتاج).
final Completer<void> _release = Completer<void>();

class _CountingRepository implements DashboardRepository {
  int loads = 0;

  @override
  Future<DashboardRawData> loadSales({
    required String companyId,
    required DashboardPeriod period,
    String? branchId,
    String? cashierUserId,
    String? cashierName,
    String? currentUserId,
    String? currentUserName,
  }) async {
    loads++;
    return const DashboardRawData(
      current: <Map<String, dynamic>>[],
      previous: <Map<String, dynamic>>[],
      trend: <Map<String, dynamic>>[],
      previousTrend: <Map<String, dynamic>>[],
      totals: null,
      payments: <Map<String, dynamic>>[],
      items: <Map<String, dynamic>>[],
      drawer: null,
    );
  }

  @override
  DashboardSnapshot compose({
    required DashboardRawData raw,
    required DashboardPeriod period,
    required Map<String, String> productNames,
    required Map<String, String> customerNames,
    required double receivables,
    required int receivablesCustomers,
    required int lowStockCount,
    required int outOfStockCount,
    required List<LowStockRow> lowStock,
    bool lowStockKnown = true,
    DateTime? updatedAt,
  }) =>
      DashboardSnapshot.empty(period);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        currentCompany: Company(
          id: 'company-1',
          name: 'شركة تجريبية',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

/// عميل بيفضل «بيحمّل» لحد ما نفتحه — زي أول رسم بالظبط.
class _SlowCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async {
    await _release.future;
    return const <Customer>[];
  }
}

void main() {
  test('الداشبورد بيسحب مرة واحدة بس مهما اتأخرت المزوّدات الجانبية', () async {
    final _CountingRepository repo = _CountingRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        dashboardRepositoryProvider.overrideWithValue(repo),
        companyContextProvider.overrideWith(_FakeContext.new),
        customersProvider.overrideWith(_SlowCustomers.new),
      ],
    );
    addTearDown(container.dispose);

    container.listen(dashboardDataProvider, (_, __) {});
    await container.read(dashboardSalesProvider.future);
    expect(repo.loads, 1, reason: 'السحب الأول');

    // العميل بيخلص تحميله بعد السحب — ده اللي كان بيعيد السحب قبل الإصلاح.
    _release.complete();
    await container.read(customersProvider.future);
    await container.read(dashboardDataProvider.future);

    expect(repo.loads, 1, reason: 'مفيش سحب تاني بعد ما مزوّد جانبي خلص');
  });
}
