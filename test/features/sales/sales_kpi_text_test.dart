// test/features/sales/sales_kpi_text_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/domain/sales_kpi_text.dart';

/// العربي بيفرّق بين المفرد والمثنى والجمع بعد الأرقام. الجمل دي بتتعرض لمستخدم
/// عربي تحت أرقام الكروت، فالفورمولا نفسها لازم تكون مضبوطة قبل الشكل.
void main() {
  group('صيغة العدد', () {
    test('واحد ومثنى', () {
      expect(invoiceCountPhrase(1), 'فاتورة واحدة');
      expect(invoiceCountPhrase(2), 'فاتورتان');
    });

    test('من 3 لـ10 جمع «فواتير»', () {
      expect(invoiceCountPhrase(3), '3 فواتير');
      expect(invoiceCountPhrase(7), '7 فواتير');
      expect(invoiceCountPhrase(10), '10 فواتير');
    });

    test('من 11 وفوق مفرد «فاتورة»', () {
      expect(invoiceCountPhrase(11), '11 فاتورة');
      expect(invoiceCountPhrase(15), '15 فاتورة');
      expect(invoiceCountPhrase(120), '120 فاتورة');
    });
  });

  group('وصف كارت مبيعات على الموبايل — من غير «هذا الشهر»', () {
    test('صفر بيتقال بجملة مش برقم', () {
      expect(monthInvoicesLabel(0), 'لا فواتير');
    });

    test('العدد بصيغته', () {
      expect(monthInvoicesLabel(1), 'فاتورة واحدة');
      expect(monthInvoicesLabel(3), '3 فواتير');
      expect(monthInvoicesLabel(15), '15 فاتورة');
    });
  });

  group('نفس العدد في شريط الديسكتوب — بالفترة', () {
    test('صفر', () {
      expect(monthInvoicesNote(0), 'لا فواتير هذا الشهر');
    });

    test('العدد بصيغته مع الفترة', () {
      expect(monthInvoicesNote(3), '3 فواتير هذا الشهر');
      expect(monthInvoicesNote(15), '15 فاتورة هذا الشهر');
    });
  });

  group('وصف كارت متبقي', () {
    test('صفر معناه مفيش سطر خالص', () {
      expect(uncollectedInvoicesSubtitle(0), isNull);
    });

    test('العدد بصيغته', () {
      expect(uncollectedInvoicesSubtitle(1), 'متبقي فاتورة واحدة');
      expect(uncollectedInvoicesSubtitle(2), 'متبقي فاتورتان');
      expect(uncollectedInvoicesSubtitle(3), 'متبقي 3 فواتير');
      expect(uncollectedInvoicesSubtitle(15), 'متبقي 15 فاتورة');
    });
  });
}
