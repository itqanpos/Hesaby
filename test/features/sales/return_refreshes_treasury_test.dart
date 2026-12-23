// test/features/sales/return_refreshes_treasury_test.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

/// مرتجع نقدي 30.00 على وردية مفتوحة كان بيسيب كارت رصيد الخزنة و«آخر
/// الحركات» بأرقام ما قبل المرتجع، وبيتصلّحوا بس عند تقفيل الوردية.
/// الاختبار ده بيثبت إن تأكيد المرتجع بينضّف مزوّدات الخزنة على طول.
class _FakeReturnsRepository implements ReturnsRepository {
  @override
  Future<SaleReturn> confirmReturn(String returnId) async => _ret();

  @override
  Future<List<SaleReturn>> listReturns(
    String companyId, {
    String? branchId,
    String? saleId,
    String? status,
    int? limit,
  }) async =>
      <SaleReturn>[_ret()];

  SaleReturn _ret() => SaleReturn(
        id: 'return-1',
        companyId: 'company-1',
        branchId: 'branch-1',
        saleId: 'sale-1',
        returnNumber: 'RET-2026-0057',
        returnDate: DateTime(2026, 12, 23),
        status: ReturnStatus.confirmed,
        subtotal: 30,
        discount: 0,
        taxAmount: 0,
        total: 30,
        refundMethod: 'cash',
        createdAt: DateTime(2026, 12, 23),
        updatedAt: DateTime(2026, 12, 23),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCompanyContext extends CompanyContextNotifier {
  _FakeCompanyContext(this._state);

  final CompanyContextState _state;

  @override
  CompanyContextState build() => _state;
}

void main() {
  test('تأكيد مرتجع نقدي بيحدّث رصيد الخزنة وحركات اليوم', () async {
    final DateTime now = DateTime(2026, 12, 23, 12);
    final Company company = Company(
      id: 'company-1',
      name: 'QA Load Test - delete me',
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    final Branch branch = Branch(
      id: 'branch-1',
      companyId: 'company-1',
      name: 'الفرع الرئيسي',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );

    int treasuryCalls = 0;
    int dayCalls = 0;

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        returnsRepositoryProvider.overrideWithValue(_FakeReturnsRepository()),
        companyContextProvider.overrideWith(
          () => _FakeCompanyContext(
            CompanyContextState(
              status: CompanyContextStatus.ready,
              companies: <Company>[company],
              currentCompany: company,
              currentBranch: branch,
            ),
          ),
        ),
        treasuryBalancesProvider.overrideWith((Ref ref) async {
          treasuryCalls++;
          return const <TreasuryBalance>[];
        }),
        cashDayTotalsProvider.overrideWith((Ref ref) async {
          dayCalls++;
          return const CashFlowSummary.empty();
        }),
      ],
    );
    addTearDown(container.dispose);

    // نسمع للمزوّدين زي الشاشة ما بتعمل، عشان الـinvalidate يسبب قراءة جديدة.
    container.listen<AsyncValue<List<TreasuryBalance>>>(
      treasuryBalancesProvider,
      (AsyncValue<List<TreasuryBalance>>? _,
          AsyncValue<List<TreasuryBalance>> __) {},
    );
    container.listen<AsyncValue<CashFlowSummary>>(
      cashDayTotalsProvider,
      (AsyncValue<CashFlowSummary>? _, AsyncValue<CashFlowSummary> __) {},
    );

    await container.read(treasuryBalancesProvider.future);
    await container.read(cashDayTotalsProvider.future);
    expect(treasuryCalls, 1);
    expect(dayCalls, 1);

    await container
        .read(returnsProvider.notifier)
        .confirmReturn(returnId: 'return-1', saleId: 'sale-1');
    await container.read(treasuryBalancesProvider.future);
    await container.read(cashDayTotalsProvider.future);

    expect(treasuryCalls, greaterThan(1),
        reason: 'رصيد الخزنة لازم يتقرا من جديد بعد المرتجع النقدي');
    expect(dayCalls, greaterThan(1),
        reason: 'وارد/صادر اليوم لازم يتقرأوا من جديد بعد المرتجع النقدي');
  });
}
