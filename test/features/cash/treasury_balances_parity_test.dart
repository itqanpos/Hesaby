// أرقام «QA Load Test - delete me» المرجعية على 1591:
//   إجمالي الخزنة 3,367.00 = درج 3,237.00 + عهد ٣ مناديب 130.00،
//   ٣ ورديات مفتوحة، والمتوقع لكل وردية ثابت.
//
// التست بيثبت إن تسريع القراءة (توازي + استعلام واحد للورديات + من غير
// قراءة أسماء الحسابات) ماغيّرش أي رقم: نفس المدخلات → نفس المخرجات.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/cash/data/datasources/cash_remote_datasource.dart';
import 'package:hesabi/features/cash/data/repositories/cash_repository_impl.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/shift_totals.dart';

Map<String, dynamic> _tx(
  String id,
  String accountId, {
  required double amount,
  required String direction,
  String? treasuryId,
  String? shiftId,
  String sourceType = 'sale',
  String at = '2026-12-23T09:00:00Z',
}) =>
    <String, dynamic>{
      'id': id,
      'company_id': 'co-1',
      'account_id': accountId,
      'treasury_id': treasuryId,
      'shift_id': shiftId,
      'direction': direction,
      'amount': amount,
      'source_type': sourceType,
      'transaction_date': at,
    };

class _FakeRemote extends CashRemoteDataSource {
  _FakeRemote() : super(null);

  int treasuriesCalls = 0;
  int batchShiftCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchTreasuries(String companyId) async {
    treasuriesCalls++;
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 't-main',
        'name': 'الدرج الرئيسي',
        'kind': 'main',
        'cash_account_id': 'acc-1',
        'branch_id': 'br-1',
      },
      <String, dynamic>{
        'id': 't-rep1',
        'name': 'عهدة مندوب ١',
        'kind': 'rep_custody',
        'cash_account_id': 'acc-2',
        'sales_rep_id': 'r1',
      },
      <String, dynamic>{
        'id': 't-rep2',
        'name': 'عهدة مندوب ٢',
        'kind': 'rep_custody',
        'cash_account_id': 'acc-3',
        'sales_rep_id': 'r2',
      },
      <String, dynamic>{
        'id': 't-rep3',
        'name': 'عهدة مندوب ٣',
        'kind': 'rep_custody',
        'cash_account_id': 'acc-4',
        'sales_rep_id': 'r3',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchSalesReps(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'r1', 'full_name': 'مندوب ١'},
        <String, dynamic>{'id': 'r2', 'full_name': 'مندوب ٢'},
        <String, dynamic>{'id': 'r3', 'full_name': 'مندوب ٣'},
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchAllTransactionsForBalance(
    String companyId,
  ) async =>
      <Map<String, dynamic>>[
        // الدرج: 1,000 − 200 + 2,000 − 57.50 + 494.50 = 3,237.00
        _tx('t1', 'acc-1', amount: 1000, direction: 'in', treasuryId: 't-main', shiftId: 'sh-a'),
        _tx('t2', 'acc-1', amount: 200, direction: 'out', treasuryId: 't-main', shiftId: 'sh-a', sourceType: 'expense'),
        _tx('t3', 'acc-1', amount: 2000, direction: 'in', treasuryId: 't-main', shiftId: 'sh-b'),
        _tx('t4', 'acc-1', amount: 57.50, direction: 'out', treasuryId: 't-main', shiftId: 'sh-b', sourceType: 'expense'),
        _tx('t5', 'acc-1', amount: 494.50, direction: 'in', treasuryId: 't-main'),
        // عهد المناديب: 100 + 20 + 10 = 130.00
        _tx('r1', 'acc-2', amount: 100, direction: 'in', treasuryId: 't-rep1'),
        _tx('r2', 'acc-3', amount: 20, direction: 'in', treasuryId: 't-rep2'),
        _tx('r3', 'acc-4', amount: 10, direction: 'in', treasuryId: 't-rep3'),
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchAccounts(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'acc-1', 'company_id': 'co-1', 'name': 'الخزنة الرئيسية', 'type': 'cash', 'is_active': true, 'created_at': '2026-01-01T00:00:00Z'},
        <String, dynamic>{'id': 'acc-2', 'company_id': 'co-1', 'name': 'عهدة ١', 'type': 'cash', 'is_active': true, 'created_at': '2026-01-01T00:00:00Z'},
        <String, dynamic>{'id': 'acc-3', 'company_id': 'co-1', 'name': 'عهدة ٢', 'type': 'cash', 'is_active': true, 'created_at': '2026-01-01T00:00:00Z'},
        <String, dynamic>{'id': 'acc-4', 'company_id': 'co-1', 'name': 'عهدة ٣', 'type': 'cash', 'is_active': true, 'created_at': '2026-01-01T00:00:00Z'},
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchCategories(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'cat-1', 'company_id': 'co-1', 'name': 'مصروف', 'kind': 'expense', 'is_system': true, 'is_active': true},
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchOpenShifts({
    required String companyId,
  }) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'sh-a', 'company_id': 'co-1', 'cashier_id': 'c1', 'user_id': 'u1', 'opened_at': '2026-12-23T08:00:00Z', 'opening_balance': 60.0, 'opening_float': 60.0, 'status': 'open', 'business_date': '2026-12-23'},
        <String, dynamic>{'id': 'sh-b', 'company_id': 'co-1', 'cashier_id': 'c2', 'user_id': 'u2', 'opened_at': '2026-12-23T08:30:00Z', 'opening_balance': 300.0, 'opening_float': 300.0, 'status': 'open', 'business_date': '2026-12-23'},
        <String, dynamic>{'id': 'sh-c', 'company_id': 'co-1', 'cashier_id': 'c3', 'user_id': 'u3', 'opened_at': '2026-12-23T09:00:00Z', 'opening_balance': 500.0, 'opening_float': 500.0, 'status': 'open', 'business_date': '2026-12-23'},
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchTransactions({
    required String companyId,
    String? accountId,
    String? shiftId,
    DateTime? fromDate,
    DateTime? toDate,
    int limit = 100,
  }) async =>
      (await fetchAllTransactionsForBalance(companyId))
          .where((Map<String, dynamic> r) => r['shift_id'] == shiftId)
          .toList();

  @override
  Future<List<Map<String, dynamic>>> fetchTransactionsForShifts({
    required String companyId,
    required List<String> shiftIds,
    int limit = 10000,
  }) async {
    batchShiftCalls++;
    return (await fetchAllTransactionsForBalance(companyId))
        .where((Map<String, dynamic> r) => shiftIds.contains(r['shift_id']))
        .toList();
  }
}

void main() {
  late _FakeRemote remote;
  late CashRepositoryImpl repo;

  setUp(() {
    remote = _FakeRemote();
    repo = CashRepositoryImpl(remote);
  });

  test('الخزنة: 3,367.00 = درج 3,237.00 + عهد 130.00 (والخزائن بتتقرا مرة واحدة)',
      () async {
    final List<TreasuryBalance> rows =
        await repo.getTreasuryBalances('co-1');

    double main = 0;
    double custody = 0;
    for (final TreasuryBalance row in rows) {
      if (row.kind == 'main') {
        main += row.balance;
      } else if (row.isRepCustody) {
        custody += row.balance;
      }
    }

    expect(main, closeTo(3237.00, 0.005), reason: 'درج الخزنة');
    expect(custody, closeTo(130.00, 0.005), reason: 'عهد ٣ مناديب');
    expect(main + custody, closeTo(3367.00, 0.005), reason: 'إجمالي الخزنة');
    // الخزائن كانت بتتقرا مرتين (مرة للجدول ومرة جوّه الافتتاحيات).
    expect(remote.treasuriesCalls, 1);
  });

  test('الورديات: المتوقع لكل وردية زي ما هو، وفي استعلام واحد', () async {
    // المسار القديم: استعلام لكل وردية.
    final Map<String, double> perShift = <String, double>{};
    for (final (String id, double opening) in <(String, double)>[
      ('sh-a', 60),
      ('sh-b', 300),
      ('sh-c', 500),
    ]) {
      final List<CashTransaction> txs = await repo.listTransactions(
        companyId: 'co-1',
        shiftId: id,
        limit: 10000,
      );
      perShift[id] = computeShiftTotals(txs).expectedFrom(opening);
    }

    // المسار الجديد: استعلام واحد لكل الورديات.
    final List<CashTransaction> all =
        await repo.listTransactionsForShifts(
      companyId: 'co-1',
      shiftIds: <String>['sh-a', 'sh-b', 'sh-c'],
    );
    final Map<String, List<CashTransaction>> byShift =
        <String, List<CashTransaction>>{};
    for (final CashTransaction tx in all) {
      (byShift[tx.shiftId!] ??= <CashTransaction>[]).add(tx);
    }

    // المسار القديم: ٣ نداءات (كل واحد بيقرا الحسابات والتصنيفات).
    // الجديد: نداء واحد لكل الورديات.
    expect(remote.batchShiftCalls, 1);
    expect(
      computeShiftTotals(byShift['sh-a'] ?? const <CashTransaction>[])
          .expectedFrom(60),
      perShift['sh-a'],
    );
    expect(
      computeShiftTotals(byShift['sh-b'] ?? const <CashTransaction>[])
          .expectedFrom(300),
      perShift['sh-b'],
    );
    expect(
      computeShiftTotals(byShift['sh-c'] ?? const <CashTransaction>[])
          .expectedFrom(500),
      perShift['sh-c'],
    );

    // الأرقام نفسها (مرجع 1591): 60+800 · 300+1,942.50 · 500.
    expect(perShift['sh-a'], closeTo(860.00, 0.005));
    expect(perShift['sh-b'], closeTo(2242.50, 0.005));
    expect(perShift['sh-c'], closeTo(500.00, 0.005));
  });
}
