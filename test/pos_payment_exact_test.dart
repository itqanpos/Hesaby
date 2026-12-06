// test/pos_payment_exact_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/pos_payment_calculation.dart';

/// Regression tests for the POS payment arithmetic.
///
/// A cart of `3 x 0.10` used to total `0.30000000000000004`. Paying
/// exactly `0.30` then looked like a partial payment (and a card payment
/// covering the invoice exactly was refused as short). These tests pin the
/// exact behaviour.
void main() {
  PosPaymentCalculation cash({
    required double input,
    required double total,
    bool hasCustomer = false,
  }) {
    return PosPaymentCalculation(
      method: PosPaymentMethod.cash,
      inputAmount: input,
      cartTotal: total,
      customerBalance: 0,
      hasCustomer: hasCustomer,
      cartIsEmpty: false,
    );
  }

  test('3 x 0.10 paid with exactly 0.30 is fully settled', () {
    final PosPaymentCalculation calc = cash(input: 0.3, total: 0.1 * 3);
    expect(calc.appliedToSale, 0.3);
    expect(calc.addedToBalance, 0);
    expect(calc.error, isNull);
    expect(calc.isFullyPaid, isTrue);
  });

  test('change on a drifted total comes out exact', () {
    final PosPaymentCalculation calc = cash(input: 0.5, total: 0.1 * 3);
    expect(calc.changeToCustomer, 0.2);
    expect(calc.appliedToSale, 0.3);
    expect(calc.isFullyPaid, isFalse);
  });

  test('a card payment covering the drifted total exactly is accepted', () {
    final PosPaymentCalculation calc = PosPaymentCalculation(
      method: PosPaymentMethod.card,
      inputAmount: 0.3,
      cartTotal: 0.1 * 3,
      customerBalance: 0,
      hasCustomer: false,
      cartIsEmpty: false,
    );
    expect(calc.error, isNull);
  });

  test('a genuinely short cash payment still needs a customer', () {
    final PosPaymentCalculation calc = cash(input: 0.2, total: 0.1 * 3);
    expect(calc.error, PosPaymentError.partialRequiresCustomer);
    expect(calc.addedToBalance, 0.1);
  });
}
