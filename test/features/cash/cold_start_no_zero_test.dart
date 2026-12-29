import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/domain/repositories/cash_repository.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_register_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/shared/widgets/app_loader.dart';

import '../../goldens/golden_harness.dart';

Shift _shift() => Shift(
      id: 'sh1',
      companyId: 'co-1',
      cashierId: 'u1',
      openedAt: DateTime(2026, 12, 25, 9, 30),
      openingBalance: 2988,
      status: 'open',
    );

Company _company() => Company(
      id: 'co-1',
      name: 'شركة الاختبار',
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

/// سياق شركة بيبدأ من غير شركة — نفس حالة التحميل البارد على الحي.
class _Ctx extends CompanyContextNotifier {
  @override
  CompanyContextState build() => const CompanyContextState();
}

class _FakeRepo implements CashRepository {
  @override
  Future<int> closeStaleShifts(String companyId) async => 0;

  @override
  Future<Shift> openShiftAuto({required String companyId, String? branchId}) =>
      throw UnimplementedError('openShiftAuto not used in this test');

  @override
  Future<Shift> recordLateShiftCount({
    required String shiftId,
    required double countedCash,
  }) =>
      throw UnimplementedError('recordLateShiftCount not used in this test');


  @override
  Future<List<CashAccount>> listAccounts(String companyId) async =>
      const <CashAccount>[];

  @override
  Future<CashOverview> getOverview(String companyId) async =>
      const CashOverview.empty();

  @override
  Future<CashFlowSummary> cashReportTotals({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async =>
      const CashFlowSummary.empty();

  @override
  Future<List<TreasuryBalance>> getTreasuryBalances(String companyId) async =>
      const <TreasuryBalance>[
        TreasuryBalance(
          treasuryId: 't1',
          name: 'خزنة الفرع الرئيسي',
          kind: 'main',
          cashAccountId: 'acc-1',
          balance: 3242,
        ),
        TreasuryBalance(
          treasuryId: 't2',
          name: 'عهد QA Rep 2',
          kind: 'rep_custody',
          cashAccountId: 'acc-2',
          balance: 130,
        ),
      ];

  @override
  Future<List<CashTransaction>> listTransactions({
    required String companyId,
    String? accountId,
    String? shiftId,
    DateTime? fromDate,
    DateTime? toDate,
    int limit = 100,
  }) async =>
      const <CashTransaction>[];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift();
}

void main() {
  setUpAll(loadGoldenFonts);

  test('مفيش شركة = «لسه بيحمّل» مش AsyncData فاضية', () {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[companyContextProvider.overrideWith(_Ctx.new)],
    );
    addTearDown(container.dispose);

    final AsyncValue<List<TreasuryBalance>> treasuries =
        container.read(treasuryBalancesProvider);
    expect(
      treasuries.hasValue,
      isFalse,
      reason: 'قيمة فاضية بتتسجّل AsyncData، فالشاشة بتحسبها أرقام وتاخد صفر',
    );
    expect(treasuries.isLoading, isTrue);

    final AsyncValue<CashFlowSummary> totals =
        container.read(cashDayTotalsProvider);
    expect(totals.hasValue, isFalse,
        reason: 'ملخص اليوم الفاضي كان بيطلّع 0.00 في شريط المؤشرات');

    final AsyncValue<CashOverview> overview = container.read(cashOverviewProvider);
    expect(overview.hasValue, isFalse);
  });

  testWidgets('التسلسل الحقيقي: شركة null → إعادة جلب → الأرقام', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const CashRegisterPage(),
      size: const Size(1366, 900),
      settle: false,
      overrides: <Override>[
        companyContextProvider.overrideWith(_Ctx.new),
        cashRepositoryProvider.overrideWithValue(_FakeRepo()),
        activeShiftProvider.overrideWith(_FakeActiveShift.new),
      ],
    );

    // (١) قبل ما سياق الشركة يوصل: مفيش أي رقم على الشاشة، ومفيش صفر.
    expect(find.textContaining('0.00'), findsNothing,
        reason: 'صفر قبل وصول الشركة');
    expect(find.byType(AppLoader), findsOneWidget,
        reason: 'الشاشة لازم تقول «بيتم التحميل» مش تعرض أرقام');

    // (٢) الشركة وصلت: البروفايدرات بتعيد الجلب، والشاشة لسه «—».
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(CashRegisterPage)),
    );
    container.read(companyContextProvider.notifier).state =
        CompanyContextState(
      status: CompanyContextStatus.ready,
      companies: <Company>[_company()],
      currentCompany: _company(),
    );
    await tester.pump();
    expect(find.textContaining('0.00'), findsNothing,
        reason: 'صفر في اللحظة بين وصول الشركة ووصول الأرصدة');

    // (٣) الأرصدة وصلت.
    await tester.pumpAndSettle();
    expect(find.textContaining('3,372'), findsWidgets);
    expect(find.textContaining('بيتم تحميل الأرصدة'), findsNothing);
  });
}
