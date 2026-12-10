// lib/features/pos/pos_payment_split.dart
//
// How one POS payment divides between four places:
//
//   * the invoice            (`sales.paid_amount`),
//   * the customer's previous balance (a customer payment row),
//   * the customer's balance as a credit (an overpayment kept on account),
//   * the change handed back in cash.
//
// The payment dialog shows these numbers *before* the cashier commits, and the
// save path posts them. Both read this class, so a preview can never disagree
// with what gets saved — a cashier who reads "الباقي للعميل 156.17" and hands
// over 396.17 has lost the customer money.
//
// Pure Dart: no Flutter, no Riverpod, no Supabase, so it is unit-testable.

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money.dart';

@immutable
class PosPaymentSplit extends Equatable {
  const PosPaymentSplit({
    required this.saleTotal,
    required this.previousBalance,
    required this.totalPaid,
    required this.hasCustomer,
    required this.excessToBalance,
  });

  /// Builds a split, clamping inputs that cannot be negative.
  factory PosPaymentSplit.of({
    required double saleTotal,
    required double previousBalance,
    required double totalPaid,
    required bool hasCustomer,
    bool excessToBalance = true,
  }) {
    return PosPaymentSplit(
      saleTotal: saleTotal < 0 ? 0 : saleTotal,
      previousBalance: previousBalance,
      totalPaid: totalPaid < 0 ? 0 : totalPaid,
      hasCustomer: hasCustomer,
      excessToBalance: excessToBalance,
    );
  }

  /// Net total of the invoice being sold right now.
  final double saleTotal;

  /// The attached customer's balance before this sale, signed: positive means
  /// the customer owes the shop, negative means the shop owes the customer.
  final double previousBalance;

  /// Everything the cashier collected in this transaction, across every
  /// payment leg.
  final double totalPaid;

  /// Whether a registered customer is attached (only then can money stay on
  /// account).
  final bool hasCustomer;

  /// When a registered customer pays more than the total due: `true` keeps the
  /// excess on their balance, `false` hands it back as cash.
  final bool excessToBalance;

  // ---------------------------------------------------------------------------
  // Derived amounts
  // ---------------------------------------------------------------------------

  Money get _sale => Money.fromDouble(saleTotal);
  Money get _balance => Money.fromDouble(previousBalance);
  Money get _paid => Money.fromDouble(totalPaid);

  /// What the customer owes right now: the invoice plus any previous balance
  /// (a credit balance reduces it). Signed, so a credit large enough to cover
  /// the invoice makes it negative.
  double get settlementTotal => (_sale + _balance).toDouble();

  /// The amount actually due, never negative. A credit balance that covers the
  /// invoice leaves nothing to collect.
  Money get due => (_sale + _balance).nonNegative;

  /// Amount that lands on the invoice itself. The database rejects
  /// `paid_amount > total`, so this never exceeds [saleTotal]; it also never
  /// exceeds what is due, because a credit balance that already covers part of
  /// the invoice must not be paid twice.
  double get appliedToSale {
    Money value = _paid > _sale ? _sale : _paid;
    final Money payable = due;
    if (value > payable) value = payable;
    return value.nonNegative.toDouble();
  }

  /// Part of the payment that settles the customer's previous debit balance.
  /// Money collected here is posted as a customer payment, not on the invoice.
  double get towardPreviousBalance {
    final Money toward = (_paid - _sale).nonNegative;
    final Money owed = _balance.nonNegative;
    return (toward >= owed ? owed : toward).toDouble();
  }

  /// Everything collected beyond the total due.
  double get excess => (_paid - due).nonNegative.toDouble();

  /// Part of the excess kept on the customer's balance (as credit).
  double get addedToBalance => hasCustomer && excessToBalance ? excess : 0;

  /// Part of the excess handed back to the customer in cash.
  double get changeToCustomer => excess - addedToBalance;

  /// The customer payment row this sale posts against their account: the part
  /// that settles the old balance plus any excess kept on account.
  double get customerPayment => (Money.fromDouble(towardPreviousBalance) +
          Money.fromDouble(addedToBalance))
      .toDouble();

  /// What is still owed after the amount entered, never negative.
  double get remaining => (due - _paid).nonNegative.toDouble();

  /// The customer's balance once this sale is saved.
  double get resultingBalance => (_balance +
          _sale -
          Money.fromDouble(appliedToSale) -
          Money.fromDouble(towardPreviousBalance) -
          Money.fromDouble(addedToBalance))
      .toDouble();

  /// Nothing left to collect and nothing left over.
  bool get isSettled => remaining <= 0.005 && excess <= 0.005;

  @override
  List<Object?> get props => <Object?>[
        saleTotal,
        previousBalance,
        totalPaid,
        hasCustomer,
        excessToBalance,
      ];
}
