// lib/features/sales/domain/sale_totals.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../../core/money/money.dart';

/// One line as the totals need it: a quantity and a unit price.
typedef SaleLineInput = ({double quantity, double unitPrice});

/// Exact totals for one sale, computed the same way everywhere.
///
/// The sale form used to fold line totals and the header discount and tax
/// as `double`s, which is how a cart of `3 x 0.10` produced a total of
/// `0.30000000000000004` and refused a payment of exactly `0.30` as a
/// partial payment. [Money] keeps every step exact; doubles are only used
/// to talk to the database and to format the screen.
@immutable
class SaleTotals extends Equatable {
  const SaleTotals({
    required this.subtotal,
    required this.discount,
    required this.taxAmount,
    required this.total,
  });

  /// Sums [lines], then applies the header discount and tax.
  ///
  /// [discount] and [tax] are the raw text of the form fields; empty or
  /// invalid text means zero, exactly as before.
  factory SaleTotals.compute({
    required Iterable<SaleLineInput> lines,
    String discount = '',
    String tax = '',
  }) {
    Money subtotal = Money.zero;
    for (final SaleLineInput line in lines) {
      subtotal = subtotal +
          lineTotal(quantity: line.quantity, unitPrice: line.unitPrice);
    }
    final Money discountAmount = Money.parseOrZero(discount);
    final Money taxAmount = Money.parseOrZero(tax);
    return SaleTotals(
      subtotal: subtotal,
      discount: discountAmount,
      taxAmount: taxAmount,
      total: subtotal - discountAmount + taxAmount,
    );
  }

  /// `quantity * unitPrice`, rounded to the stored 4-decimal precision.
  static Money lineTotal({
    required double quantity,
    required double unitPrice,
  }) =>
      Money.fromDouble(unitPrice).times(quantity);

  /// Sum of the lines, before discount and tax.
  final Money subtotal;

  /// Header-level discount.
  final Money discount;

  /// Header-level tax amount.
  final Money taxAmount;

  /// `subtotal - discount + taxAmount`.
  final Money total;

  /// What is still owed after [paid] was paid. Never negative.
  Money amountDueAfter(Money paid) => (total - paid).nonNegative;

  /// Whether [paid] is an acceptable payment for this sale.
  ///
  /// Mirrors the SQL CHECK `paid_amount <= total` and the form validation.
  bool canPay(Money paid) => !paid.isNegative && paid <= total;

  @override
  List<Object?> get props => <Object?>[subtotal, discount, taxAmount, total];
}
