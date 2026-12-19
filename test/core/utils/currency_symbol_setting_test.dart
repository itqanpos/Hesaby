// test/core/utils/currency_symbol_setting_test.dart
//
// إعداد «رمز العملة» في «إعدادات الشركة»: لما يكون مفعّل، المبالغ بتظهر
// بالرمز زي ما هي؛ ولما يكون مقفول، بتظهر أرقام بس في كل الشاشات والطباعة.
// الأرقام نفسها ما بتتغيّرش.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money_format.dart';
import 'package:hesabi/core/printing/pdf_shared_components.dart';
import 'package:hesabi/core/utils/formatters.dart';

void main() {
  tearDown(() {
    AppFormatters.setShowCurrencySymbol(true);
    AppFormatters.setCurrencyCode('EGP');
  });

  group('AppFormatters.money', () {
    test('بيظهر الرمز لما الإعداد مفعّل', () {
      AppFormatters.setShowCurrencySymbol(true);
      expect(AppFormatters.money(1250.5), 'ج.م 1,250.50');
      expect(AppFormatters.money(32), 'ج.م 32.00');
    });

    test('بيختفي الرمز (والمسافة بتاعته) لما الإعداد مقفول', () {
      AppFormatters.setShowCurrencySymbol(false);
      expect(AppFormatters.money(1250.5), '1,250.50');
      expect(AppFormatters.money(32), '32.00');
      expect(AppFormatters.money(-7.5), '-7.50');
    });

    test('الكاش بيتحدّث لما الإعداد يتغيّر في نفس الجلسة', () {
      AppFormatters.setShowCurrencySymbol(true);
      expect(AppFormatters.money(10), contains('ج.م'));
      AppFormatters.setShowCurrencySymbol(false);
      expect(AppFormatters.money(10), '10.00');
      AppFormatters.setShowCurrencySymbol(true);
      expect(AppFormatters.money(10), 'ج.م 10.00');
    });

    test('الأرقام نفسها ما بتتغيّرش مع الإعداد', () {
      AppFormatters.setShowCurrencySymbol(true);
      final String withSymbol = AppFormatters.money(12345.67);
      AppFormatters.setShowCurrencySymbol(false);
      final String withoutSymbol = AppFormatters.money(12345.67);
      expect(withSymbol.replaceAll('ج.م', '').trim(), withoutSymbol);
      expect(AppFormatters.moneyPlain(12345.67), '12,345.67');
    });
  });

  group('أشكال المبلغ التانية', () {
    test('signedMoney', () {
      AppFormatters.setShowCurrencySymbol(true);
      expect(AppFormatters.signedMoney(500), '+ 500.00 ج.م');
      AppFormatters.setShowCurrencySymbol(false);
      expect(AppFormatters.signedMoney(500), '+ 500.00');
      expect(AppFormatters.signedMoney(-500), '− 500.00');
    });

    test('balanceWithCurrency', () {
      AppFormatters.setShowCurrencySymbol(false);
      expect(AppFormatters.balanceWithCurrency(250), '250.00');
      expect(AppFormatters.balanceWithCurrency(-40), 'له 40.00');
    });

    test('amountPrefix / amountSuffix / amountSymbol', () {
      AppFormatters.setShowCurrencySymbol(true);
      expect(AppFormatters.amountPrefix, 'ج.م ');
      expect(AppFormatters.amountSuffix, ' ج.م');
      expect(AppFormatters.amountSymbol, 'ج.م');

      AppFormatters.setShowCurrencySymbol(false);
      expect(AppFormatters.amountPrefix, '');
      expect(AppFormatters.amountSuffix, '');
      expect(AppFormatters.amountSymbol, '');
      // الرمز الخام بيفضل موجود للابلات الوحدة.
      expect(AppFormatters.currencySymbol, 'ج.م');
    });

    test('withCurrencyUnit', () {
      AppFormatters.setShowCurrencySymbol(true);
      expect(AppFormatters.withCurrencyUnit('سعر البيع'), 'سعر البيع (ج.م)');
      AppFormatters.setShowCurrencySymbol(false);
      expect(AppFormatters.withCurrencyUnit('سعر البيع'), 'سعر البيع');
    });
  });

  group('المستندات والطباعة', () {
    test('MoneyFormat.money بيتبع الإعداد لو محدش مرّر showCurrency', () {
      AppFormatters.setShowCurrencySymbol(true);
      expect(MoneyFormat.money(32, currency: 'ج.م'), '32.00 ج.م');
      AppFormatters.setShowCurrencySymbol(false);
      expect(MoneyFormat.money(32, currency: 'ج.م'), '32.00');
    });

    test('التمرير الصريح بيغلب الإعداد (إيصال بباراميتر خاص)', () {
      AppFormatters.setShowCurrencySymbol(false);
      expect(
        MoneyFormat.money(32, currency: 'ج.م', showCurrency: true),
        '32.00 ج.م',
      );
      AppFormatters.setShowCurrencySymbol(true);
      expect(
        MoneyFormat.money(32, currency: 'ج.م', showCurrency: false),
        '32.00',
      );
    });

    test('PdfSharedFormat.money بيتبع الإعداد', () {
      AppFormatters.setShowCurrencySymbol(true);
      expect(PdfSharedFormat.money(19.5), '19.50 ج.م');
      AppFormatters.setShowCurrencySymbol(false);
      expect(PdfSharedFormat.money(19.5), '19.50');
    });
  });

  group('عملة الشركة', () {
    test('الرمز بيتغيّر مع عملة الشركة، والإعداد بيخفيه بس', () {
      AppFormatters.setCurrencyCode('SAR');
      AppFormatters.setShowCurrencySymbol(true);
      expect(AppFormatters.money(10), 'ر.س 10.00');
      AppFormatters.setShowCurrencySymbol(false);
      expect(AppFormatters.money(10), '10.00');
    });
  });
}
