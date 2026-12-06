// lib/core/money/money.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// Exact money arithmetic for Hesabi.
///
/// Every monetary column in the database is `numeric(15,4)`, so the exact
/// unit used here is 1/10000 of the currency unit. [Money] stores that
/// amount in an `int`, which makes addition, subtraction and comparison
/// exact — no binary floating point drift such as
/// `0.1 + 0.2 == 0.30000000000000004`.
///
/// Doubles only appear at the edges:
/// * when reading from or writing to Supabase (`numeric(15,4)` <-> double),
/// * when formatting a value for display.
///
/// `numeric(15,4)` allows 11 integer digits, so the largest storable value
/// is 99,999,999,999.9999 = 999,999,999,999,999 [units], far below the
/// int64 limit (9.22e18).
@immutable
class Money extends Equatable implements Comparable<Money> {
  const Money._(this.units);

  /// Number of [units] in one currency unit: the database keeps 4 decimals.
  static const int unitsPerUnit = 10000;

  /// Zero.
  static const Money zero = Money._(0);

  /// Builds an amount from raw 1/10000 units.
  factory Money.fromUnits(int units) => Money._(units);

  /// Converts a double that came from the database or from older code.
  ///
  /// A value read from a `numeric(15,4)` column is exactly representable
  /// once rounded, so this is lossless for stored amounts. Values with
  /// more than 4 decimals are rounded half away from zero, the same rule
  /// Postgres applies when storing them.
  factory Money.fromDouble(double value) {
    if (!value.isFinite) {
      throw ArgumentError.value(value, 'value', 'Money must be finite');
    }
    return Money._((value * unitsPerUnit).round());
  }

  /// Parses user input such as `12.5`, `1,250` or `-3.75`.
  ///
  /// Returns `null` when the text is empty or not a plain decimal number.
  /// Digits past the 4th decimal are rounded half up, so what the user
  /// types and what the database stores are always the same amount.
  static Money? tryParse(String? raw) {
    if (raw == null) return null;
    final String text = raw.trim().replaceAll(',', '').replaceAll(' ', '');
    if (text.isEmpty) return null;
    final RegExpMatch? match =
        RegExp(r'^(-)?(\d*)(?:\.(\d*))?$').firstMatch(text);
    if (match == null) return null;

    final String whole = match.group(2) ?? '';
    final String fraction = match.group(3) ?? '';
    if (whole.isEmpty && fraction.isEmpty) return null;
    if (whole.length > 15) return null;

    final int wholeValue = whole.isEmpty ? 0 : int.parse(whole);
    final String padded = '${fraction}00000'.substring(0, 5);
    final int stored = int.parse(padded.substring(0, 4));
    final int roundUp = int.parse(padded[4]) >= 5 ? 1 : 0;
    final int magnitude = wholeValue * unitsPerUnit + stored + roundUp;
    return Money._(match.group(1) == '-' ? -magnitude : magnitude);
  }

  /// Like [tryParse], but empty or invalid text means [zero].
  static Money parseOrZero(String? raw) => tryParse(raw) ?? zero;

  /// Sums raw amounts exactly, for totals that arrive as doubles.
  static Money sum(Iterable<double> values) {
    Money total = zero;
    for (final double value in values) {
      total = total + Money.fromDouble(value);
    }
    return total;
  }

  /// The amount in 1/10000 units.
  final int units;

  bool get isZero => units == 0;

  bool get isPositive => units > 0;

  bool get isNegative => units < 0;

  /// The same amount, never below zero.
  Money get nonNegative => units < 0 ? zero : this;

  /// The plain double form, for the database boundary and for formatting.
  double toDouble() => units / unitsPerUnit;

  Money operator +(Money other) => Money._(units + other.units);

  Money operator -(Money other) => Money._(units - other.units);

  Money operator -() => Money._(-units);

  /// Multiplies by a non-money factor: a quantity, a ratio, a percentage.
  ///
  /// The result is rounded half away from zero to the stored 1/10000 unit.
  Money times(num factor) {
    if (factor is int) return Money._(units * factor);
    final double result = units * factor.toDouble();
    if (!result.isFinite) {
      throw ArgumentError.value(factor, 'factor', 'Money must be finite');
    }
    return Money._(result.round());
  }

  /// Rounds to the currency's minor unit (2 decimals), half away from zero.
  Money roundedToCents() {
    final int sign = units < 0 ? -1 : 1;
    final int cents = (units.abs() + 50) ~/ 100;
    return Money._(sign * cents * 100);
  }

  Money min(Money other) => units <= other.units ? this : other;

  Money max(Money other) => units >= other.units ? this : other;

  @override
  int compareTo(Money other) => units.compareTo(other.units);

  bool operator <(Money other) => units < other.units;

  bool operator <=(Money other) => units <= other.units;

  bool operator >(Money other) => units > other.units;

  bool operator >=(Money other) => units >= other.units;

  @override
  List<Object?> get props => <Object?>[units];

  /// Plain decimal text with trailing zeros trimmed: `12.34`, `12`, `-0.5`.
  @override
  String toString() {
    final int magnitude = units.abs();
    final String sign = units < 0 ? '-' : '';
    final int whole = magnitude ~/ unitsPerUnit;
    final int fraction = magnitude % unitsPerUnit;
    if (fraction == 0) return '$sign$whole';
    String digits = fraction.toString().padLeft(4, '0');
    while (digits.endsWith('0')) {
      digits = digits.substring(0, digits.length - 1);
    }
    return '$sign$whole.$digits';
  }
}
