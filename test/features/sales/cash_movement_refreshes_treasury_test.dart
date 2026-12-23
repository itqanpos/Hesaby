// test/features/sales/cash_movement_refreshes_treasury_test.dart
//
// كل مسار بيكتب فلوس كاش لازم ينضّف مزوّدات الخزنة، وإلا الشاشة المفتوحة
// بتفضل بأرقام قديمة لحد ما المستخدم يعمل تحميل كامل.
//
// الحالتين اللي اتثبتوا على «QA Load Test - delete me»:
//   * مرتجع نقدي 30.00  → الرصيد فضل 3,148.00 والدرج 3,018.00
//   * بيع نقدي 22.00    → الشاشة ما اتغيرتش خالص، وبعد تحميل جديد بقت 3,140.00

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/sales/domain/entities/customer_payment.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart' show Customer;
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

class _FakeSalesRepository implements SalesRepository {
  @override
  Future<Sale> confirmSale(String saleId) async => _sale();

  @override
  Future<List<Sale>> listSales(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  }) async =>
      <Sale>[_sale()];

  Sale _sale() {
    final DateTime now = DateTime(2026, 12, 23, 13, 50);
    return Sale(
      id: 'sale-1',
      companyId: 'company-1',
      branchId: 'branch-1',
      saleDate: now,
      status: SaleStatus.confirmed,
      subtotal: 22,
      discount: 0,
      taxAmount: 0,
      total: 22,
      paidAmount: 22,
      paymentStatus: PaymentStatus.paid,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCustomerRepository implements CustomerRepository {
  @override
  Future<List<Customer>> listCustomers(
    String companyId, {
    bool includeInactive = false,
  }) async =>
      const <Customer>[];

  @override
  Future<CustomerPayment> recordPayment({
    required String companyId,
    required String customerId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
    String? shiftId,
    String? clientUuid,
  }) async =>
      CustomerPayment(
        id: 'payment-1',
        companyId: companyId,
        customerId: customerId,
        amount: amount,
        method: method,
        createdAt: DateTime(2026, 12, 23, 13, 55),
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

  ({ProviderContainer container, int Function() treasuryCalls, int Function() dayCalls})
      build() {
    int treasury = 0;
    int day = 0;
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        salesRepositoryProvider.overrideWithValue(_FakeSalesRepository()),
        customerRepositoryProvider
            .overrideWithValue(_FakeCustomerRepository()),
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
          treasury++;
          return const <TreasuryBalance>[];
        }),
        cashDayTotalsProvider.overrideWith((Ref ref) async {
          day++;
          return const CashFlowSummary.empty();
        }),
      ],
    );
    container.listen<AsyncValue<List<TreasuryBalance>>>(
      treasuryBalancesProvider,
      (AsyncValue<List<TreasuryBalance>>? _,
          AsyncValue<List<TreasuryBalance>> __) {},
    );
    container.listen<AsyncValue<CashFlowSummary>>(
      cashDayTotalsProvider,
      (AsyncValue<CashFlowSummary>? _, AsyncValue<CashFlowSummary> __) {},
    );
    return (
      container: container,
      treasuryCalls: () => treasury,
      dayCalls: () => day,
    );
  }

  test('البيع النقدي بيحدّث رصيد الخزنة وحركات اليوم', () async {
    final ({ProviderContainer container, int Function() treasuryCalls, int Function() dayCalls})
        h = build();
    addTearDown(h.container.dispose);

    await h.container.read(treasuryBalancesProvider.future);
    await h.container.read(cashDayTotalsProvider.future);
    expect(h.treasuryCalls(), 1);
    expect(h.dayCalls(), 1);

    // الـfake مابيعرفش كل حاجة الـreload بيطلبها، فبنسيب الخطأ يحصل بعد
    // التنضيف — اللي بنقيسه هو إن المزوّدات اتقرأت من جديد.
    try {
      await h.container.read(salesProvider.notifier).confirmSale('sale-1');
    } on Object {
      // متوقع: بيانات الـfake ناقصة.
    }
    await h.container.read(treasuryBalancesProvider.future);
    await h.container.read(cashDayTotalsProvider.future);

    expect(h.treasuryCalls(), greaterThan(1),
        reason: 'البيع النقدي بيكتب حركة خزنة، والكارت لازم يتقرا من جديد');
    expect(h.dayCalls(), greaterThan(1),
        reason: 'وارد اليوم لازم يتقرا من جديد بعد البيع النقدي');
  });

  test('تحصيل دفعة عميل كاش بيحدّث رصيد الخزنة', () async {
    final ({ProviderContainer container, int Function() treasuryCalls, int Function() dayCalls})
        h = build();
    addTearDown(h.container.dispose);

    await h.container.read(treasuryBalancesProvider.future);
    await h.container.read(cashDayTotalsProvider.future);
    expect(h.treasuryCalls(), 1);

    try {
      await h.container.read(customersProvider.notifier).recordPayment(
            customerId: 'customer-1',
            amount: 50,
            method: 'cash',
          );
    } on Object {
      // متوقع: بيانات الـfake ناقصة.
    }
    await h.container.read(treasuryBalancesProvider.future);
    await h.container.read(cashDayTotalsProvider.future);

    expect(h.treasuryCalls(), greaterThan(1),
        reason: 'الدفعة الكاش بتدخل الدرج، فرصيد الخزنة لازم يتقرا من جديد');
    expect(h.dayCalls(), greaterThan(1),
        reason: 'وارد اليوم لازم يتقرا من جديد بعد تحصيل كاش');
  });
}
