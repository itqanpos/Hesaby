// test/pos_payment_entry_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_entry.dart';

/// The cashier types every payment amount, so a fresh entry must start with an
/// empty field — a pre-filled amount is money the cashier never entered.
void main() {
  test('a zero amount leaves the field empty', () {
    final PosPaymentEntry entry = PosPaymentEntry(
      method: PosPaymentMethod.cash,
      amount: 0,
    );
    addTearDown(entry.dispose);

    expect(entry.controller.text, isEmpty);
  });

  test('a whole amount is written without decimals', () {
    final PosPaymentEntry entry = PosPaymentEntry(
      method: PosPaymentMethod.cash,
      amount: 150,
    );
    addTearDown(entry.dispose);

    expect(entry.controller.text, '150');
  });

  test('a fractional amount keeps two decimals', () {
    final PosPaymentEntry entry = PosPaymentEntry(
      method: PosPaymentMethod.card,
      amount: 12.5,
    );
    addTearDown(entry.dispose);

    expect(entry.controller.text, '12.50');
  });
}
