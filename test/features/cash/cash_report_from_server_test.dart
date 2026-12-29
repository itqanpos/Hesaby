// test/features/cash/cash_report_from_server_test.dart
//
// أرقام تقرير الخزنة من السيرفر. الشاشة كانت بتحمّل 20,000 حركة (الأحدث
// الأول) وتجمع منهم، فرصيد البداية — اللي بيتبني من أقدم الحركات — أول رقم
// يغلط. الاختبار بيدّي المستودع أرقام السيرفر ويتأكد إن اللي بيتعرض هو هي،
// وإن العكس بيتسمّى استرداد مش بيع.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/domain/repositories/cash_repository.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_report_providers.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';

class _FakeCashRepository implements CashRepository {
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


  int totalsCalls = 0;
  int breakdownCalls = 0;

  @override
  Future<CashFlowSummary> cashReportTotals({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    totalsCalls++;
    return const CashFlowSummary(
      openingBalance: 1500,
      totalIn: 2719.25,
      totalOut: 0,
      transactionCount: 412,
      cashIn: 2719.25,
    );
  }

  @override
  Future<List<CashReportBucket>> cashReportBreakdown({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    breakdownCalls++;
    return const <CashReportBucket>[
      CashReportBucket(
        isAccount: false,
        bucketId: null,
        bucketName: null,
        sourceType: 'sale',
        isReversal: false,
        isInflow: true,
        total: 3000,
        count: 400,
      ),
      CashReportBucket(
        isAccount: false,
        bucketId: null,
        bucketName: null,
        sourceType: 'sale',
        isReversal: true,
        isInflow: false,
        total: 280.75,
        count: 12,
      ),
      CashReportBucket(
        isAccount: true,
        bucketId: 'acc-1',
        bucketName: 'الخزنة',
        sourceType: null,
        isReversal: false,
        isInflow: true,
        total: 2719.25,
        count: 412,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'company-1',
          name: 'شركة اختبار',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

void main() {
  test('the report bundle is built from the server figures', () async {
    final _FakeCashRepository repo = _FakeCashRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        cashRepositoryProvider.overrideWithValue(repo),
        companyContextProvider.overrideWith(_CompanyContext.new),
      ],
    );
    addTearDown(container.dispose);

    final CashReportBundle bundle =
        await container.read(cashReportsProvider.future);

    expect(repo.totalsCalls, 1);
    expect(repo.breakdownCalls, 1);
    expect(bundle.summary.openingBalance, 1500);
    expect(bundle.summary.totalIn, 2719.25);
    expect(bundle.summary.transactionCount, 412,
        reason: 'العدد من السيرفر، مش عدد الصفوف المحمّلة');
    expect(bundle.summary.closingBalance, 1500 + 2719.25);

    // التصنيفات: بيع نقدي واسترداد منفصلين، والحساب في جدوله.
    expect(bundle.byCategory.map((CashCategoryBreakdown c) => c.categoryName),
        containsAll(<String>['بيع نقدي', 'استرداد نقدي — إلغاء فاتورة']));
    expect(bundle.byAccount.single.accountName, 'الخزنة');
    expect(bundle.byAccount.single.totalIn, 2719.25);
  });

  test('the bucket labels keep a refund apart from a cash sale', () {
    const CashReportBucket sale = CashReportBucket(
      isAccount: false,
      bucketId: null,
      bucketName: null,
      sourceType: 'sale',
      isReversal: false,
      isInflow: true,
      total: 3000,
      count: 400,
    );
    const CashReportBucket refund = CashReportBucket(
      isAccount: false,
      bucketId: null,
      bucketName: null,
      sourceType: 'sale',
      isReversal: true,
      isInflow: false,
      total: 280.75,
      count: 12,
    );
    const CashReportBucket categorised = CashReportBucket(
      isAccount: false,
      bucketId: null,
      bucketName: 'كهرباء',
      sourceType: 'expense',
      isReversal: false,
      isInflow: false,
      total: 100,
      count: 1,
    );

    expect(labelForBucket(sale), 'بيع نقدي');
    expect(labelForBucket(refund), 'استرداد نقدي — إلغاء فاتورة');
    expect(labelForBucket(categorised), 'كهرباء');
  });

  test('a sale refund is a reversal even when the server omits the flag', () {
    // النسخة المنفَّذة من cash_report_breakdown مش بترجّع is_reversal، فلازم
    // الاسترداد يتعرف من الاتجاه بدل ما يتسمّى «بيع نقدي».
    expect(
      bucketIsReversal(serverFlag: null, isInflow: false, sourceType: 'sale'),
      isTrue,
    );
    expect(
      bucketIsReversal(serverFlag: null, isInflow: true, sourceType: 'sale'),
      isFalse,
    );
    expect(
      bucketIsReversal(serverFlag: true, isInflow: true, sourceType: 'sale'),
      isTrue,
      reason: 'لو السيرفر قالها، كلامه هو اللي بيمشي',
    );
    expect(
      bucketIsReversal(serverFlag: null, isInflow: false, sourceType: 'expense'),
      isFalse,
    );
  });
}
