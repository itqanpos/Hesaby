// test/core/money/money_format_test.dart
//
// شكل المبلغ المطبوع: منزلتين عشريتين دايماً + رمز العملة. الباج اللي
// اتشاف في مراجعة إيصال 80مم: «32» بدل «32.00 ج.م».

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money_format.dart';
import 'package:hesabi/features/pos/domain/services/receipt_number_format.dart';

void main() {
  group('MoneyFormat.plain', () {
    test('whole amounts keep two decimals', () {
      expect(MoneyFormat.plain(32), '32.00');
      expect(MoneyFormat.plain(0), '0.00');
      expect(MoneyFormat.plain(1000), '1,000.00');
      expect(MoneyFormat.plain(1234567), '1,234,567.00');
    });

    test('fractions keep exactly two decimals', () {
      expect(MoneyFormat.plain(32.5), '32.50');
      expect(MoneyFormat.plain(0.1), '0.10');
      expect(MoneyFormat.plain(1250.456), '1,250.46');
    });

    test('negatives keep the sign, near-zero does not print -0.00', () {
      expect(MoneyFormat.plain(-32), '-32.00');
      expect(MoneyFormat.plain(-0.001), '0.00');
      expect(MoneyFormat.plain(-1250.5), '-1,250.50');
    });
  });

  group('MoneyFormat.money', () {
    test('appends the currency symbol', () {
      expect(MoneyFormat.money(32, currency: 'ج.م'), '32.00 ج.م');
      expect(MoneyFormat.money(1250.5, currency: 'ج.م'), '1,250.50 ج.م');
    });

    test('omits the symbol when the caller hides it or has none', () {
      expect(MoneyFormat.money(32, currency: 'ج.م', showCurrency: false), '32.00');
      expect(MoneyFormat.money(32, currency: ''), '32.00');
      expect(MoneyFormat.money(32, currency: '  '), '32.00');
    });
  });

  group('ReceiptNumberFormat.money', () {
    test('always two decimals plus symbol', () {
      expect(ReceiptNumberFormat.money(32, currency: 'ج.م'), '32.00 ج.م');
      expect(ReceiptNumberFormat.money(32, currency: ''), '32.00');
      expect(ReceiptNumberFormat.money(32.25, currency: 'ج.م'), '32.25 ج.م');
    });

    test('thousands grouping on the whole part only', () {
      expect(
        ReceiptNumberFormat.money(1234567.891, currency: 'ج.م'),
        '1,234,567.89 ج.م',
      );
    });
  });

  test('ReceiptNumberFormat and PdfSharedFormat agree on the same value', () {
    const double value = 1250.5;
    final String receipt = ReceiptNumberFormat.money(value, currency: 'ج.م');
    final String shared = MoneyFormat.money(value, currency: 'ج.م');
    expect(receipt, shared);
  });
}
