// lib/features/pos/domain/services/pos_tax_calculator.dart

import '../../../../core/money/money.dart';

/// Tax and total rules for a POS sale.
///
/// Pure Dart, with no Flutter or Riverpod imports, so every screen (totals
/// bar, pay button, bottom panel, payment dialog, receipt) can share it and
/// it can be unit-tested directly.
abstract final class PosTaxCalculator {
  /// Rounds an amount to two decimals (the currency's minor unit).
  static double roundMoney(double value) =>
      Money.fromDouble(value).roundedToCents().toDouble();

  /// Tax for a sale.
  ///
  /// * A manual tax amount entered in the cart wins when it is positive.
  /// * Otherwise the company default rate applies to the amount after discount.
  /// * Never negative, and no tax when the base is zero.
  static double taxFor({
    required double afterDiscount,
    required double manualTax,
    required double defaultTaxRate,
  }) {
    if (manualTax > 0) {
      return roundMoney(manualTax);
    }
    final Money base = Money.fromDouble(afterDiscount).nonNegative;
    if (defaultTaxRate <= 0 || base.isZero) {
      return 0;
    }
    return base.times(defaultTaxRate / 100).roundedToCents().toDouble();
  }

  /// Net total: amount after discount plus tax. Never negative.
  static double totalFor({
    required double afterDiscount,
    required double tax,
  }) {
    final Money base = Money.fromDouble(afterDiscount).nonNegative;
    return (base + Money.fromDouble(tax)).roundedToCents().toDouble();
  }
}
