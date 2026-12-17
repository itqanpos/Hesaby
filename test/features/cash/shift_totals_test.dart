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
  DateTime? at,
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
      transactionDate: at ?? DateTime(2026, 12, 13),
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

  group('تفصيل صافي النقد', () {
    final List<CashTransaction> shiftTransactions = <CashTransaction>[
      _tx(direction: CashDirection.inFlow, amount: 3980, sourceType: 'sale'),
      _tx(direction: CashDirection.outFlow, amount: 120, sourceType: 'sale_return'),
      _tx(
        direction: CashDirection.outFlow,
        amount: 42,
        sourceType: 'supplier_payment',
      ),
      _tx(direction: CashDirection.outFlow, amount: 57.50, sourceType: 'expense'),
      _tx(direction: CashDirection.inFlow, amount: 100, sourceType: 'customer_payment'),
      _tx(
        direction: CashDirection.inFlow,
        amount: 700,
        sourceType: 'sale',
        accountType: CashAccountType.card,
      ),
      _tx(
        direction: CashDirection.inFlow,
        amount: 500,
        sourceType: 'shift_opening',
      ),
    ];

    test('كل حركة نقدية بتقع في سطر واحد بالظبط', () {
      final ShiftTotals totals = computeShiftTotals(shiftTransactions);

      expect(totals.salesCash, 3980);
      expect(totals.salesReturns, 120);
      expect(totals.supplierPayments, 42);
      // أخرى = دفعة عميل 100 داخل − مصروف 57.50 خارج.
      expect(totals.otherNet, closeTo(42.50, 0.001));
      // البطاقة والافتتاحي بره الدرج.
      expect(totals.cardIn, 700);
    });

    test('السطور بتجمع على صافي النقد دايمًا', () {
      final ShiftTotals totals = computeShiftTotals(shiftTransactions);

      final double fromLines = totals.salesCash -
          totals.salesReturns -
          totals.supplierPayments +
          totals.otherNet;

      expect(fromLines, closeTo(totals.netCash, 0.001));
      // والمتوقع = الافتتاحي + الصافي.
      expect(totals.expectedFrom(500), closeTo(500 + totals.netCash, 0.001));
    });

    test('«أخرى» بيظهر بس لما يكون فيه حركة تانية', () {
      final List<String> withOther = <String>[
        for (final ShiftCashLine line
            in computeShiftTotals(shiftTransactions).cashLines)
          line.label,
      ];
      expect(withOther, contains('أخرى'));
      expect(withOther, contains('بيع نقدي'));
      expect(withOther, contains('مرتجعات'));
      expect(withOther, contains('دفعة مورد'));

      final List<String> onlyThree = <String>[
        for (final ShiftCashLine line in computeShiftTotals(<CashTransaction>[
          _tx(direction: CashDirection.inFlow, amount: 100, sourceType: 'sale'),
        ]).cashLines)
          line.label,
      ];
      expect(onlyThree, isNot(contains('أخرى')));
    });

    test('آخر حركة = أحدث حركة على الوردية، والافتتاحي مش حركة', () {
      final ShiftTotals totals = computeShiftTotals(<CashTransaction>[
        _tx(
          direction: CashDirection.inFlow,
          amount: 500,
          sourceType: 'shift_opening',
          at: DateTime(2026, 12, 17, 9, 0),
        ),
        _tx(
          direction: CashDirection.inFlow,
          amount: 100,
          sourceType: 'sale',
          at: DateTime(2026, 12, 17, 9, 30),
        ),
        _tx(
          direction: CashDirection.outFlow,
          amount: 20,
          sourceType: 'expense',
          at: DateTime(2026, 12, 17, 11, 15),
        ),
      ]);

      expect(totals.lastMovement, DateTime(2026, 12, 17, 11, 15));
    });
  });

  test('«أخرى» بيحمل المبلغ موجب والإشارة في incoming', () {
    final ShiftTotals totals = computeShiftTotals(<CashTransaction>[
      _tx(direction: CashDirection.inFlow, amount: 2000, sourceType: 'sale'),
      _tx(direction: CashDirection.outFlow, amount: 57.50, sourceType: 'expense'),
    ]);

    final ShiftCashLine other =
        totals.cashLines.firstWhere((ShiftCashLine l) => l.label == 'أخرى');
    // الورق بيعرض المبلغ في عمود «صادر» — لازم يبقى موجب، والسالب في
    // signedAmount بس.
    expect(other.amount, 57.50);
    expect(other.incoming, isFalse);
    expect(other.signedAmount, -57.50);
  });
}
