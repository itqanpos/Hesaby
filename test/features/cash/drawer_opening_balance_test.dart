// test/features/cash/drawer_opening_balance_test.dart
//
// عيب اختبار يوم المحل: وردية افتتاحية 5,000 و«رصيد الدرج الرئيسي 0.00» و
// «إجمالي النقدية 0.00»، فالشراء النقدي والمرتجع بيترفضوا بـ«المتاح: 0.00».
//
// السبب: الافتتاحي إقرار بمكان الفلوس مش إيداع (#214)، فمفيش حركة في دفتر
// الخزنة، ورصيد الخزنة كان بيتحسب من الدفتر بس. القاعدة دلوقتي واحدة:
// النقدية في الدرج = افتتاحي الوردية المفتوحة + صافي حركاتها.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/data/datasources/cash_remote_datasource.dart';
import 'package:hesabi/features/cash/data/repositories/cash_repository_impl.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/shift_totals.dart';

class _FakeRemote extends CashRemoteDataSource {
  _FakeRemote({this.transactions = const <Map<String, dynamic>>[], this.shifts = const <Map<String, dynamic>>[]})
      : super(null);

  final List<Map<String, dynamic>> transactions;
  final List<Map<String, dynamic>> shifts;

  @override
  Future<List<Map<String, dynamic>>> fetchAccounts(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'acc-1',
          'company_id': companyId,
          'name': 'نقدية',
          'type': 'cash',
          'is_active': true,
          'created_at': '2026-01-01T00:00:00Z',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchTreasuries(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 't-main',
          'name': 'خزنة الفرع الرئيسي',
          'kind': 'main',
          'cash_account_id': 'acc-1',
          'branch_id': 'b-1',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchSalesReps(String companyId) async =>
      <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> fetchAllTransactionsForBalance(
    String companyId,
  ) async =>
      transactions;

  @override
  Future<List<Map<String, dynamic>>> fetchOpenShifts({
    required String companyId,
  }) async =>
      shifts;
}

class _FakeRemoteTwoTreasuries extends _FakeRemote {
  _FakeRemoteTwoTreasuries({
    super.transactions,
    super.shifts,
  });

  @override
  Future<List<Map<String, dynamic>>> fetchTreasuries(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 't-main',
          'name': 'خزنة الفرع الرئيسي',
          'kind': 'main',
          'cash_account_id': 'acc-1',
          'branch_id': 'b-1',
        },
        <String, dynamic>{
          'id': 't-custody',
          'name': 'عهد QA Rep 2',
          'kind': 'rep_custody',
          'cash_account_id': null,
          'sales_rep_id': 'rep-2',
          'branch_id': 'b-1',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchSalesReps(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'rep-2', 'full_name': 'QA Rep 2'},
      ];
}

Map<String, dynamic> _shift({String id = 's-1', double float = 5000}) =>
    <String, dynamic>{
      'id': id,
      'branch_id': 'b-1',
      'opening_float': float,
      'opening_balance': float,
    };

Map<String, dynamic> _tx({
  required String direction,
  required double amount,
  String? shiftId,
  String sourceType = 'manual',
}) =>
    <String, dynamic>{
      'account_id': 'acc-1',
      'treasury_id': 't-main',
      'shift_id': shiftId,
      'source_type': sourceType,
      'direction': direction,
      'amount': amount,
    };

void main() {
  test('الافتتاحي بيدخل رصيد الخزنة مرة واحدة — الدرج مش صفر', () async {
    final repository = CashRepositoryImpl(
      _FakeRemote(shifts: <Map<String, dynamic>>[_shift()]),
    );

    final CashOverview overview = await repository.getOverview('company-1');
    expect(overview.balances.single.balance, closeTo(5000, 0.001));
    expect(overview.totalBalance, closeTo(5000, 0.001));

    final List<TreasuryBalance> treasuries =
        await repository.getTreasuryBalances('company-1');
    expect(treasuries.single.balance, closeTo(5000, 0.001),
        reason: '«رصيد الدرج الرئيسي» لازم يعرض الفلوس اللي في الدرج');
  });

  test('شركة جديدة: shift_opening في الدفتر + إيداع يدوي 5,000 → 10,000', () async {
    // الحالة اللي بيهم محمد: أول وردية في شركة جديدة. افتتاحيها بقى حركة
    // shift_opening في الدفتر (202612253500)، فأي فلوس تتحط بعد كده زيادة
    // لازم تتجمع عليه. لو الرقم طلع 5,000 يبقى ده عيب.
    final repository = CashRepositoryImpl(
      _FakeRemote(
        shifts: <Map<String, dynamic>>[_shift()],
        transactions: <Map<String, dynamic>>[
          _tx(
            direction: 'in',
            amount: 5000,
            shiftId: 's-1',
            sourceType: 'shift_opening',
          ),
          _tx(direction: 'in', amount: 5000, shiftId: 's-1'),
        ],
      ),
    );

    final CashOverview overview = await repository.getOverview('company-1');
    expect(overview.balances.single.balance, closeTo(10000, 0.001),
        reason: 'الافتتاحي مسجّل في الدفتر + إيداع 5,000 زيادة');

    final List<TreasuryBalance> treasuries =
        await repository.getTreasuryBalances('company-1');
    expect(treasuries.single.balance, closeTo(10000, 0.001));
  });

  test('افتتاحي 5,000 من غير أي حركة + إيداع يدوي 5,000 → 5,000', () async {
    // الحالة اللي فيها خلاف: الشركة قديمة وافتتاحيها مش مسجّل في الدفتر،
    // والكاشير سجّل إيداع 5,000. القاعدة الحالية بتعتبر الدفتر هو المرجع بعد
    // أول حركة، فالإيداع هو نفسه الـ5,000 اللي في الدرج (مش 5,000 زيادة).
    // الشاشة مش بتخبي الفرق: «درج الوردية» بيقول 10,000 (افتتاحي + حركة)،
    // وسطر «فلوس على الحساب برّه الوردية الحالية» بيقول −5,000.
    final repository = CashRepositoryImpl(
      _FakeRemote(
        shifts: <Map<String, dynamic>>[_shift()],
        transactions: <Map<String, dynamic>>[
          _tx(direction: 'in', amount: 5000, shiftId: 's-1'),
        ],
      ),
    );

    final CashOverview overview = await repository.getOverview('company-1');
    expect(overview.balances.single.balance, closeTo(5000, 0.001),
        reason: 'الدفتر مرجع بعد أول حركة؛ الفرق بيظهر كسطر في الشاشة مش بيتضاف');
  });

  test('ورديات مفتوحة على حساب فيه حركة: الإجمالي = الدفتر (QA Load Test)', () async {
    // ٣ ورديات مفتوحة افتتاحياتها 60 + 2,088 + 2,988 = 5,136، والدفتر 3,242
    // + عهدة 130. قبل الإصلاح الشاشة كانت بتقول 8,508 = 3,372 + 5,136.
    final repository = CashRepositoryImpl(
      _FakeRemoteTwoTreasuries(
        shifts: <Map<String, dynamic>>[
          _shift(id: 's-1', float: 60),
          _shift(id: 's-2', float: 2088),
          _shift(id: 's-3', float: 2988),
        ],
        transactions: <Map<String, dynamic>>[
          _tx(direction: 'in', amount: 3000, shiftId: 's-3'),
          _tx(direction: 'in', amount: 264, shiftId: 's-3'),
          _tx(direction: 'out', amount: 22, shiftId: 's-3'),
          <String, dynamic>{
            'account_id': null,
            'treasury_id': 't-custody',
            'shift_id': null,
            'source_type': 'custody_transfer_in',
            'direction': 'in',
            'amount': 130,
          },
        ],
      ),
    );

    final List<TreasuryBalance> treasuries =
        await repository.getTreasuryBalances('company-1');
    final double drawer = treasuries
        .where((TreasuryBalance t) => t.kind == 'main')
        .fold<double>(0, (double s, TreasuryBalance t) => s + t.balance);
    final double custody = treasuries
        .where((TreasuryBalance t) => t.isRepCustody)
        .fold<double>(0, (double s, TreasuryBalance t) => s + t.balance);
    final double total = treasuries.fold<double>(
        0, (double s, TreasuryBalance t) => s + t.balance);

    expect(drawer, closeTo(3242, 0.001),
        reason: 'الدرج = الدفتر، من غير افتتاحيات الورديات التانية');
    expect(custody, closeTo(130, 0.001));
    expect(total, closeTo(3372, 0.001),
        reason: 'الإجمالي = مجموع الحركات، مش الحركات + الافتتاحيات');
  });

  test('وردية ليها حركة shift_opening في الدفتر مايتعدش افتتاحيها مرتين', () async {
    final repository = CashRepositoryImpl(
      _FakeRemote(
        shifts: <Map<String, dynamic>>[_shift()],
        transactions: <Map<String, dynamic>>[
          _tx(
            direction: 'in',
            amount: 5000,
            shiftId: 's-1',
            sourceType: 'shift_opening',
          ),
        ],
      ),
    );

    final CashOverview overview = await repository.getOverview('company-1');
    expect(overview.balances.single.balance, closeTo(5000, 0.001),
        reason: 'داتا قديمة من قبل #214: الافتتاحي في الدفتر خلاص');
  });

  test('الافتتاحي والـ«متوقع» بيقروا من نفس القاعدة', () async {
    final totals = computeShiftTotals(<CashTransaction>[
      CashTransaction(
        id: 'c-1',
        companyId: 'company-1',
        accountId: 'acc-1',
        accountName: 'نقدية',
        accountType: CashAccountType.cash,
        direction: CashDirection.inFlow,
        amount: 5000,
        sourceType: 'manual',
        transactionDate: DateTime(2026, 12, 25, 9),
      ),
    ]);

    expect(
      totals.expectedFrom(5000),
      closeTo(drawerCash(openingFloat: 5000, netCash: totals.netCash), 0.001),
    );
    expect(totals.expectedFrom(5000), closeTo(10000, 0.001));
  });
}
