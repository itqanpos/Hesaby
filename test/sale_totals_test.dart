// test/sale_totals_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/sales/domain/sale_totals.dart';

/// Unit tests for [SaleTotals] — the arithmetic behind the sale form.
void main() {
  test('sums lines, then applies discount and tax', () {
    final SaleTotals totals = SaleTotals.compute(
      lines: <SaleLineInput>[
        (quantity: 3, unitPrice: 0.1),
        (quantity: 2, unitPrice: 12.35),
        (quantity: 1, unitPrice: 100),
      ],
      discount: '5',
      tax: '14',
    );
    // 0.30 + 24.70 + 100 = 125, then 125 - 5 + 14 = 134.
    expect(totals.subtotal, Money.parseOrZero('125'));
    expect(totals.discount, Money.parseOrZero('5'));
    expect(totals.taxAmount, Money.parseOrZero('14'));
    expect(totals.total, Money.parseOrZero('134'));
  });

  test('a 3 x 0.10 cart totals exactly 0.30 and accepts a 0.30 payment',
      () {
    final SaleTotals totals = SaleTotals.compute(
      lines: <SaleLineInput>[(quantity: 3, unitPrice: 0.1)],
    );
    expect(totals.total.toString(), '0.3');
    expect(totals.canPay(Money.parseOrZero('0.3')), isTrue);
    expect(totals.amountDueAfter(Money.parseOrZero('0.3')), Money.zero);
  });

  test('empty or invalid discount and tax text mean zero', () {
    final SaleTotals totals = SaleTotals.compute(
      lines: <SaleLineInput>[(quantity: 2, unitPrice: 5)],
      discount: '',
      tax: 'abc',
    );
    expect(totals.discount, Money.zero);
    expect(totals.taxAmount, Money.zero);
    expect(totals.total, Money.parseOrZero('10'));
  });

  test('amount due never goes negative and rejects overpayment', () {
    final SaleTotals totals = SaleTotals.compute(
      lines: <SaleLineInput>[(quantity: 1, unitPrice: 100)],
    );
    expect(totals.amountDueAfter(Money.parseOrZero('40')),
        Money.parseOrZero('60'));
    expect(totals.amountDueAfter(Money.parseOrZero('150')), Money.zero);
    expect(totals.canPay(Money.parseOrZero('150')), isFalse);
    expect(totals.canPay(Money.parseOrZero('-1')), isFalse);
    expect(totals.canPay(Money.zero), isTrue);
  });

  test('fractional quantities keep the stored precision', () {
    final SaleTotals totals = SaleTotals.compute(
      lines: <SaleLineInput>[(quantity: 1.5, unitPrice: 10.3333)],
    );
    // 10.3333 x 1.5 = 15.49995, rounded half up to the stored 4 decimals.
    expect(totals.subtotal, Money.parseOrZero('15.5'));
  });
}
