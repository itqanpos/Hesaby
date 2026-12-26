// سطور الرصيد على الإيصال: الاتجاه جزء من المعلومة، مش تفصيلة.
//
// الحالة اللي كشفت العيب: عميل له عندنا 4.00، فاتورة 606، مطلوب 602. الإيصال
// كان بيطبع «الرصيد السابق 4.00» — رقم مطلق جنب أرقام أكبر منه، فأي قارئ
// هيفهم إن الـ4 اتخصمت من الفاتورة مش إنها رصيد دائن قديم.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/services/receipt_balance_lines.dart';
import 'package:hesabi/l10n/app_localizations.dart';
import 'package:hesabi/l10n/app_localizations_ar.dart';

String _money(double v) => v.toStringAsFixed(2);

void main() {
  setUp(() {
    L10n.current = const AppLocalizationsAr();
  });

  group('الرصيد السابق', () {
    test('موجب = عليه، والرقم زي ما هو', () {
      final ReceiptMoneyLine? line = receiptPreviousBalanceLine(4, _money);
      expect(line, isNotNull);
      expect(line!.label, 'الرصيد السابق');
      expect(line.amount, '4.00');
    });

    test('سالب = له عندنا، والعنوان بيقولها', () {
      final ReceiptMoneyLine? line = receiptPreviousBalanceLine(-4, _money);
      expect(line, isNotNull);
      expect(line!.label, 'الرصيد السابق (له عندنا)');
      expect(line.amount, '4.00');
    });

    test('صفر أو مش موجود = مفيش سطر', () {
      expect(receiptPreviousBalanceLine(0, _money), isNull);
      expect(receiptPreviousBalanceLine(null, _money), isNull);
    });
  });

  group('المطلوب', () {
    test('رصيد دائن صغير بيتخصم من الفاتورة', () {
      final ReceiptMoneyLine line = receiptDueLine(606, -4, _money);
      expect(line.label, 'المطلوب');
      expect(line.amount, '602.00');
    });

    test('رصيد مدين بيتضاف على الفاتورة', () {
      expect(receiptDueLine(606, 4, _money).amount, '610.00');
    });

    test('رصيد دائن أكبر من الفاتورة: المطلوب صفر مش رقم سالب', () {
      final ReceiptMoneyLine line = receiptDueLine(606, -700, _money);
      expect(line.amount, '0.00',
          reason: '«-94.00» على ورقة عميل مطلوب منه فلوس = غلط');
    });

    test('مفيش رصيد سابق: المطلوب = الإجمالي', () {
      expect(receiptDueLine(606, null, _money).amount, '606.00');
    });
  });
}
