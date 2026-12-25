// test/features/cash/late_movements_test.dart
//
// وردية اتقفلت، وبعدها وصلت حركة (بيعة أو مصروف أو تحصيل أوفلاين اتزامن
// متأخر). الحركة بتتحسب على الوردية صح، لكن المتوقع والفرق المتخزنين وقت
// الإقفال مش بيتغيّروا — فالتقرير لازم يقول إن فيه حركات متأخرة.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/shift_totals.dart';

CashTransaction _tx({
  required DateTime createdAt,
  double amount = 100,
  CashDirection direction = CashDirection.inFlow,
  CashAccountType type = CashAccountType.cash,
  String sourceType = 'sale',
}) =>
    CashTransaction(
      id: 't-$createdAt',
      companyId: 'company-1',
      accountId: 'acc-1',
      accountName: 'نقدية',
      accountType: type,
      direction: direction,
      amount: amount,
      sourceType: sourceType,
      transactionDate: createdAt,
      createdAt: createdAt,
    );

Shift _shift({DateTime? closedAt}) => Shift(
      id: 's-1',
      companyId: 'company-1',
      cashierId: 'c-1',
      openedAt: DateTime(2026, 12, 25, 8),
      closedAt: closedAt,
      openingBalance: 5000,
      status: closedAt == null ? 'open' : 'closed',
    );

void main() {
  final DateTime closedAt = DateTime(2026, 12, 25, 12);

  test('وردية مفتوحة: مفيش حركات متأخرة', () {
    final LateMovements late = lateMovements(
      _shift(),
      <CashTransaction>[_tx(createdAt: DateTime(2026, 12, 25, 13))],
    );
    expect(late.isEmpty, isTrue);
  });

  test('حركة وصلت بعد القفل بتتعد وبتتحسب بالصافي', () {
    final LateMovements late = lateMovements(
      _shift(closedAt: closedAt),
      <CashTransaction>[
        _tx(createdAt: DateTime(2026, 12, 25, 11)),
        _tx(createdAt: DateTime(2026, 12, 25, 13), amount: 120),
        _tx(
          createdAt: DateTime(2026, 12, 25, 14),
          amount: 20,
          direction: CashDirection.outFlow,
          sourceType: 'expense',
        ),
      ],
    );
    expect(late.count, 2);
    expect(late.net, closeTo(100, 0.001));
  });

  test('حركة بطاقة متأخرة بتتعد بس مش بتدخل صافي الدرج', () {
    final LateMovements late = lateMovements(
      _shift(closedAt: closedAt),
      <CashTransaction>[
        _tx(
          createdAt: DateTime(2026, 12, 25, 13),
          amount: 50,
          type: CashAccountType.card,
        ),
      ],
    );
    expect(late.count, 1);
    expect(late.net, 0);
  });

  test('الافتتاحي مايتعدش حركة متأخرة', () {
    final LateMovements late = lateMovements(
      _shift(closedAt: closedAt),
      <CashTransaction>[
        _tx(
          createdAt: DateTime(2026, 12, 25, 13),
          amount: 5000,
          sourceType: 'shift_opening',
        ),
      ],
    );
    expect(late.isEmpty, isTrue);
  });
}
