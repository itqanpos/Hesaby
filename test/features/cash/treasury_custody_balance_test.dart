// test/features/cash/treasury_custody_balance_test.dart
//
// عهدة مندوب مربوطة بخزنة من غير `cash_account_id` (عهدة خالد إبراهيم في
// شركة الأمانة: 2,500.00). قبل الإصلاح كان رصيدها بيتحسب بالحساب بس فكان
// بيطلع 0.00 — الإجمالي صح والتفصيل ناقص. الاختبار ده بيثبت إن الرصيد بقى
// بيتحسب من `treasury_id` لما الحساب مش موجود.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/data/datasources/cash_remote_datasource.dart';
import 'package:hesabi/features/cash/data/repositories/cash_repository_impl.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';

class _FakeRemote extends CashRemoteDataSource {
  _FakeRemote() : super(null);

  @override
  Future<List<Map<String, dynamic>>> fetchTreasuries(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 't-main',
          'name': 'خزنة الفرع الرئيسي',
          'kind': 'main',
          'cash_account_id': 'acc-1',
        },
        <String, dynamic>{
          'id': 't-custody',
          'name': 'عهدة خالد إبراهيم',
          'kind': 'rep_custody',
          'cash_account_id': null,
          'sales_rep_id': 'rep-1',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchSalesReps(String companyId) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'rep-1', 'full_name': 'خالد إبراهيم'},
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchAllTransactionsForBalance(
    String companyId,
  ) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'account_id': 'acc-1',
          'treasury_id': 't-main',
          'direction': 'in',
          'amount': 44689.95,
        },
        // العهدة: حركة على الخزنة من غير حساب.
        <String, dynamic>{
          'account_id': null,
          'treasury_id': 't-custody',
          'direction': 'in',
          'amount': 2500,
        },
        <String, dynamic>{
          'account_id': null,
          'treasury_id': 't-custody',
          'direction': 'out',
          'amount': 0,
        },
      ];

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
}

void main() {
  test('عهدة من غير حساب بتاخد رصيدها من treasury_id', () async {
    final CashRepositoryImpl repository = CashRepositoryImpl(_FakeRemote());
    final List<TreasuryBalance> rows =
        await repository.getTreasuryBalances('company-1');

    final TreasuryBalance main = rows.firstWhere(
      (TreasuryBalance t) => t.treasuryId == 't-main',
    );
    final TreasuryBalance custody = rows.firstWhere(
      (TreasuryBalance t) => t.treasuryId == 't-custody',
    );

    expect(main.balance, closeTo(44689.95, 0.001));
    expect(custody.balance, closeTo(2500, 0.001),
        reason: 'رصيد العهدة ما يبقاش صفر لمجرد إن مفيش cash_account_id');
    expect(custody.isRepCustody, isTrue);
    expect(custody.salesRepName, 'خالد إبراهيم');
  });
}
