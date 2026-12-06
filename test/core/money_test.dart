// test/core/money_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money.dart';

/// Unit tests for [Money].
///
/// These lock in the two properties the whole money refactor depends on:
/// stored amounts survive the double round-trip unchanged, and arithmetic
/// on them never drifts.
void main() {
  group('fromDouble', () {
    test('keeps the stored 4-decimal precision', () {
      expect(Money.fromDouble(0.1).units, 1000);
      expect(Money.fromDouble(12.3456).units, 123456);
      expect(Money.fromDouble(-3.75).units, -37500);
    });

    test('collapses binary drift onto the intended amount', () {
      expect(Money.fromDouble(0.1 + 0.2).units, 3000);
      expect(Money.fromDouble(0.1 * 3).units, 3000);
      expect(Money.fromDouble(1.005 * 100).units, 1005000);
    });

    test('rounds past the 4th decimal half away from zero', () {
      expect(Money.fromDouble(1.00005).units, 10001);
      expect(Money.fromDouble(1.00004).units, 10000);
    });

    test('rejects non-finite values', () {
      expect(() => Money.fromDouble(double.nan), throwsArgumentError);
      expect(() => Money.fromDouble(double.infinity), throwsArgumentError);
    });
  });

  group('tryParse', () {
    test('reads plain, grouped and negative input', () {
      expect(Money.tryParse('12.5')!.units, 125000);
      expect(Money.tryParse('1,250')!.units, 12500000);
      expect(Money.tryParse(' 7 ')!.units, 70000);
      expect(Money.tryParse('-3.75')!.units, -37500);
      expect(Money.tryParse('.5')!.units, 5000);
    });

    test('rounds the 5th decimal half up, like the database', () {
      expect(Money.tryParse('0.00005')!.units, 1);
      expect(Money.tryParse('0.00004')!.units, 0);
    });

    test('rejects empty and non-numeric input', () {
      expect(Money.tryParse(null), isNull);
      expect(Money.tryParse(''), isNull);
      expect(Money.tryParse('   '), isNull);
      expect(Money.tryParse('abc'), isNull);
      expect(Money.tryParse('1.2.3'), isNull);
      expect(Money.tryParse('-'), isNull);
      expect(Money.parseOrZero('abc'), Money.zero);
      expect(Money.parseOrZero(null), Money.zero);
    });
  });

  group('arithmetic', () {
    test('adds without binary drift', () {
      Money total = Money.zero;
      for (int i = 0; i < 10; i++) {
        total = total + Money.fromDouble(0.1);
      }
      expect(total, Money.fromDouble(1));
      expect(total.toString(), '1');
    });

    test('multiplies a unit price by a quantity exactly', () {
      expect(Money.fromDouble(0.1).times(3), Money.fromDouble(0.3));
      expect(Money.fromDouble(19.99).times(7).toString(), '139.93');
      expect(Money.fromDouble(12.3456).times(1.5).toString(), '18.5184');
    });

    test('compares exactly where doubles do not', () {
      final Money sum = Money.fromDouble(0.1) + Money.fromDouble(0.2);
      expect(sum, Money.fromDouble(0.3));
      expect(sum > Money.fromDouble(0.3), isFalse);
      expect(sum >= Money.fromDouble(0.3), isTrue);
      expect(sum.compareTo(Money.fromDouble(0.3)), 0);
    });

    test('sums raw amounts exactly', () {
      expect(Money.sum(<double>[0.1, 0.2]), Money.fromDouble(0.3));
      expect(Money.sum(<double>[0.1, 0.2, 0.3]), Money.fromDouble(0.6));
      expect(Money.sum(const <double>[]), Money.zero);
    });

    test('roundedToCents rounds to two decimals', () {
      expect(Money.fromDouble(4.6662).roundedToCents(), Money.fromDouble(4.67));
      expect(Money.fromDouble(4.6649).roundedToCents(), Money.fromDouble(4.66));
      expect(Money.fromDouble(12.6).roundedToCents(), Money.fromDouble(12.6));
      expect(Money.fromDouble(-4.6662).roundedToCents(),
          Money.fromDouble(-4.67));
    });

    test('nonNegative floors at zero', () {
      final Money due = Money.fromDouble(5) - Money.fromDouble(8);
      expect(due.isNegative, isTrue);
      expect(due.nonNegative, Money.zero);
    });
  });

  test('toString trims trailing zeros', () {
    expect(Money.fromDouble(12.34).toString(), '12.34');
    expect(Money.fromDouble(12).toString(), '12');
    expect(Money.fromDouble(-0.5).toString(), '-0.5');
    expect(Money.zero.toString(), '0');
  });
}
