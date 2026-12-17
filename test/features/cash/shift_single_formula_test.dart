// test/features/cash/shift_single_formula_test.dart
//
// «المتوقع» كان مكتوب مرتين: `shiftExpectedProvider` بيستخدم الدالة المشتركة،
// و`shiftAvailableCashProvider` بيعيد نفس الحساب بإيده. الاختبار ده بيثبت إن
// الاتنين بقوا رقم واحد من نفس المصدر، عشان أول تعديل في المعادلة مايفرّقهمش.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';

final Shift _shift = Shift(
  id: 'sh-1',
  companyId: 'company-1',
  cashierId: 'm-1',
  userId: 'user-1',
  openedAt: DateTime(2026, 12, 17, 9, 0),
  openingBalance: 500,
  status: 'open',
);

CashTransaction _tx(
  String id,
  double amount, {
  required CashDirection direction,
  required String sourceType,
}) =>
    CashTransaction(
      id: id,
      companyId: 'company-1',
      accountId: 'acc-1',
      accountName: 'الخزنة الرئيسية',
      accountType: CashAccountType.cash,
      direction: direction,
      amount: amount,
      sourceType: sourceType,
      transactionDate: DateTime(2026, 12, 17, 10, 0),
      shiftId: 'sh-1',
    );

final List<CashTransaction> _txs = <CashTransaction>[
  _tx('t1', 3980, direction: CashDirection.inFlow, sourceType: 'sale'),
  _tx('t2', 120, direction: CashDirection.outFlow, sourceType: 'sale_return'),
  _tx('t3', 42, direction: CashDirection.outFlow, sourceType: 'supplier_payment'),
];

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift;
}

void main() {
  test('النقد المتاح = المتوقع، من نفس الحساب', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        activeShiftProvider.overrideWith(_FakeActiveShift.new),
        shiftTransactionsProvider.overrideWith(
          (Ref ref, String id) async => _txs,
        ),
      ],
    );
    addTearDown(container.dispose);

    final double? available =
        await container.read(shiftAvailableCashProvider.future);
    final double expected = await container.read(
      shiftExpectedProvider((
        shiftId: _shift.id,
        openingBalance: _shift.openingBalance,
      )).future,
    );

    expect(available, expected);
    // 500 + (3,980 − 120 − 42) = 4,318.
    expect(available, 4318);
  });

  test('الملخص بيرجّع المتوقع وآخر حركة مع بعض', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        shiftTransactionsProvider.overrideWith(
          (Ref ref, String id) async => _txs,
        ),
      ],
    );
    addTearDown(container.dispose);

    final ShiftSummary summary = await container.read(
      shiftSummaryProvider((
        shiftId: _shift.id,
        openingBalance: _shift.openingBalance,
      )).future,
    );

    expect(summary.expected, 4318);
    expect(summary.totals.salesCash, 3980);
    expect(summary.totals.supplierPayments, 42);
    expect(summary.lastMovement, DateTime(2026, 12, 17, 10, 0));
  });
}
