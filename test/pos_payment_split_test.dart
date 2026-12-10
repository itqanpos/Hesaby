// test/pos_payment_split_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/pos_payment_split.dart';

/// The payment dialog shows a split before the cashier commits, and the save
/// path posts the same split. These tests pin the numbers both sides read.
///
/// The case that used to break: a customer with an old balance pays more than
/// the invoice but less than the total due. The preview measured the excess
/// against the invoice alone, so it either showed change that was never handed
/// back or hid change that was.
void main() {
  PosPaymentSplit split({
    required double saleTotal,
    required double totalPaid,
    double previousBalance = 0,
    bool hasCustomer = false,
    bool excessToBalance = true,
  }) {
    return PosPaymentSplit.of(
      saleTotal: saleTotal,
      previousBalance: previousBalance,
      totalPaid: totalPaid,
      hasCustomer: hasCustomer,
      excessToBalance: excessToBalance,
    );
  }

  group('cash customer, no previous balance', () {
    test('exact payment settles the sale', () {
      final PosPaymentSplit s = split(saleTotal: 100, totalPaid: 100);

      expect(s.appliedToSale, 100);
      expect(s.towardPreviousBalance, 0);
      expect(s.customerPayment, 0);
      expect(s.excess, 0);
      expect(s.changeToCustomer, 0);
      expect(s.remaining, 0);
      expect(s.resultingBalance, 0);
      expect(s.isSettled, isTrue);
    });

    test('overpayment is change, never a balance', () {
      final PosPaymentSplit s = split(saleTotal: 100, totalPaid: 150);

      expect(s.appliedToSale, 100);
      expect(s.excess, 50);
      expect(s.addedToBalance, 0);
      expect(s.changeToCustomer, 50);
      expect(s.remaining, 0);
    });

    test('part payment leaves a remainder', () {
      final PosPaymentSplit s = split(saleTotal: 100, totalPaid: 40);

      expect(s.appliedToSale, 40);
      expect(s.remaining, 60);
      expect(s.changeToCustomer, 0);
    });
  });

  group('registered customer with an old debit balance', () {
    // 240.00 from before, 2,803.83 invoice → 3,043.83 due altogether.
    const double previous = 240;
    const double invoice = 2803.83;

    test('paying less than the invoice leaves the old balance untouched', () {
      final PosPaymentSplit s = split(
        saleTotal: invoice,
        previousBalance: previous,
        totalPaid: 2500,
        hasCustomer: true,
      );

      expect(s.appliedToSale, 2500);
      expect(s.towardPreviousBalance, 0);
      expect(s.customerPayment, 0);
      expect(s.remaining, closeTo(543.83, 0.001));
      expect(s.resultingBalance, closeTo(543.83, 0.001));
    });

    test(
        'paying over the invoice but under the total settles the old balance '
        'first and shows no change', () {
      final PosPaymentSplit s = split(
        saleTotal: invoice,
        previousBalance: previous,
        totalPaid: 2900,
        hasCustomer: true,
      );

      expect(s.appliedToSale, closeTo(invoice, 0.001));
      expect(s.towardPreviousBalance, closeTo(96.17, 0.001));
      expect(s.customerPayment, closeTo(96.17, 0.001));
      expect(s.excess, 0);
      expect(s.changeToCustomer, 0);
      expect(s.remaining, closeTo(143.83, 0.001));
      expect(s.resultingBalance, closeTo(143.83, 0.001));
    });

    test('paying the total due leaves nothing owed', () {
      final PosPaymentSplit s = split(
        saleTotal: invoice,
        previousBalance: previous,
        totalPaid: 3043.83,
        hasCustomer: true,
      );

      expect(s.towardPreviousBalance, closeTo(previous, 0.001));
      expect(s.excess, 0);
      expect(s.remaining, 0);
      expect(s.resultingBalance, 0);
      expect(s.isSettled, isTrue);
    });

    test('overpaying the total due keeps the excess on account', () {
      final PosPaymentSplit s = split(
        saleTotal: invoice,
        previousBalance: previous,
        totalPaid: 3200,
        hasCustomer: true,
      );

      expect(s.excess, closeTo(156.17, 0.001));
      expect(s.addedToBalance, closeTo(156.17, 0.001));
      expect(s.changeToCustomer, 0);
      expect(s.customerPayment, closeTo(396.17, 0.001));
      expect(s.resultingBalance, closeTo(-156.17, 0.001));
    });

    test('the change shown is the change handed back', () {
      final PosPaymentSplit s = split(
        saleTotal: invoice,
        previousBalance: previous,
        totalPaid: 3200,
        hasCustomer: true,
        excessToBalance: false,
      );

      expect(s.changeToCustomer, closeTo(156.17, 0.001));
      expect(s.addedToBalance, 0);
      expect(s.customerPayment, closeTo(previous, 0.001));
      expect(s.resultingBalance, 0);
    });
  });

  group('registered customer in credit', () {
    test('credit balance comes off the invoice', () {
      final PosPaymentSplit s = split(
        saleTotal: 200,
        previousBalance: -40,
        totalPaid: 160,
        hasCustomer: true,
      );

      expect(s.settlementTotal, 160);
      expect(s.appliedToSale, 160);
      expect(s.remaining, 0);
      expect(s.resultingBalance, 0);
    });

    test('credit larger than the invoice leaves nothing to collect', () {
      final PosPaymentSplit s = split(
        saleTotal: 200,
        previousBalance: -300,
        totalPaid: 0,
        hasCustomer: true,
      );

      expect(s.settlementTotal, -100);
      expect(s.due.toDouble(), 0);
      expect(s.remaining, 0);
      expect(s.resultingBalance, -100);
      expect(s.isSettled, isTrue);
    });
  });

  test('every pound collected lands in exactly one place', () {
    const List<double> balances = <double>[-300, -40, 0, 120, 240, 1000];
    const List<double> invoices = <double>[0, 50, 200, 2803.83];
    const List<double> paid = <double>[0, 30, 200, 2500, 2900, 3043.83, 3200];
    const List<bool> toBalance = <bool>[true, false];

    for (final double balance in balances) {
      for (final double invoice in invoices) {
        for (final double payment in paid) {
          for (final bool keep in toBalance) {
            final PosPaymentSplit s = PosPaymentSplit.of(
              saleTotal: invoice,
              previousBalance: balance,
              totalPaid: payment,
              hasCustomer: true,
              excessToBalance: keep,
            );

            // Money in = invoice leg + old-balance leg + credit kept + change.
            expect(
              s.appliedToSale +
                  s.towardPreviousBalance +
                  s.addedToBalance +
                  s.changeToCustomer,
              closeTo(payment, 0.01),
              reason: 'balance=$balance invoice=$invoice paid=$payment '
                  'keep=$keep',
            );

            // The invoice leg never exceeds the invoice.
            expect(s.appliedToSale, lessThanOrEqualTo(invoice + 0.001));

            // Whatever is left over is either owed or handed back, not both.
            expect(s.remaining <= 0.005 || s.excess <= 0.005, isTrue);
          }
        }
      }
    }
  });
}
