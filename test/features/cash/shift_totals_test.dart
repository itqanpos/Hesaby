// test/features/cash/shift_totals_test.dart
//
// معادلة «المتوقع» واحدة في التطبيق كله، والاختبار ده بيثبت الحدود اللي
// بتفرق: البطاقة مش في الدرج، والافتتاحي مايتعدّش مرتين، والمرتجعات بتظهر.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/shift_totals.dart';

CashTransaction _tx({
  required CashDirection direction,
  required double amount,
  CashAccountType accountType = CashAccountType.cash,
  String? sourceType,
  String? notes,
}) =>
    CashTransaction(
      id: 'tx',
      companyId: 'c',
      accountId: 'a',
      accountName: 'الخزنة',
      accountType: accountType,
      direction: direction,
      amount: amount,
      sourceType: sourceType ?? 'manual',
      transactionDate: DateTime(2026, 12, 13),
      notes: notes,
    );

void main() {
  test('expected = opening + cash in - cash out', () {
    final ShiftTotals totals = computeShiftTotals(<CashTransaction>[
      _tx(direction: CashDirection.inFlow, amount: 200),
      _tx(direction: CashDirection.outFlow, amount: 50),
    ]);

    expect(totals.cashIn, 200);
    expect(totals.cashOut, 50);
    expect(totals.netCash, 150);
    expect(totals.expectedFrom(500), 650);
  });

  test('card money is not in the drawer and does not move expected', () {
    final ShiftTotals totals = computeShiftTotals(<CashTransaction>[
      _tx(
        direction: CashDirection.inFlow,
        amount: 300,
        accountType: CashAccountType.card,
      ),
    ]);

    expect(totals.cardIn, 300);
    expect(totals.netCash, 0);
    expect(totals.expectedFrom(500), 500);
  });

  test('the opening float written as a movement is not counted twice', () {
    final ShiftTotals totals = computeShiftTotals(<CashTransaction>[
      _tx(
        direction: CashDirection.inFlow,
        amount: 500,
        sourceType: 'shift_opening',
      ),
    ]);

    expect(totals.cashIn, 0);
    expect(totals.expectedFrom(500), 500);
  });

  test('reversals and sale returns are reported as returns', () {
    final ShiftTotals totals = computeShiftTotals(<CashTransaction>[
      _tx(
        direction: CashDirection.outFlow,
        amount: 40,
        notes: 'عكس الحركة: بيع نقدي',
      ),
      _tx(
        direction: CashDirection.outFlow,
        amount: 10,
        sourceType: 'sale_return',
      ),
    ]);

    expect(totals.returnsOut, 50);
    expect(totals.cashOut, 50);
  });
}
