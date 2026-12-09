import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/money/app_currency.dart';
import 'package:hesabi/core/printing/pdf_shared_components.dart';
import 'package:hesabi/core/utils/formatters.dart';

void main() {
  tearDown(() => AppFormatters.setCurrencyCode('EGP'));

  test('every code has a symbol', () {
    for (final String c in AppCurrency.codes) {
      expect(AppCurrency.symbolOf(c), isNotEmpty);
    }
    expect(AppCurrency.symbolOf('SAR'), 'ر.س');
    expect(AppCurrency.symbolOf('USD'), r'$');
  });

  test('unknown or null code falls back to EGP', () {
    expect(AppCurrency.normalize('XXX'), 'EGP');
    expect(AppCurrency.symbolOf(null), 'ج.م');
  });

  test('money follows the company currency', () {
    expect(AppFormatters.money(1500), contains('ج.م'));
    AppFormatters.setCurrencyCode('SAR');
    expect(AppFormatters.money(1500), contains('ر.س'));
    expect(AppFormatters.money(1500), isNot(contains('ج.م')));
    expect(PdfSharedFormat.money(1500), contains('ر.س'));
    expect(AppFormatters.signedMoney(-20), contains('ر.س'));
  });
}
