import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/utils/phone_copy.dart';

void main() {
  group('phoneForClipboard', () {
    test('بيسيب الأرقام اللاتينية زي ما هي', () {
      expect(phoneForClipboard('01000000000'), '01000000000');
    });

    test('بيحوّل الأرقام العربي-هندية للاتينية', () {
      expect(phoneForClipboard('٠١٠٠٠٠٠٠٠٠٠'), '01000000000');
      expect(phoneForClipboard('۰۱۰۰۰۰۰۰۰۰۰'), '01000000000');
    });

    test('بيشيل المسافات والشرطات والأقواس', () {
      expect(phoneForClipboard('0100 000 0000'), '01000000000');
      expect(phoneForClipboard('0100-000-0000'), '01000000000');
      expect(phoneForClipboard('(010) 0000.000'), '0100000000');
      expect(phoneForClipboard(' 0100 000 0000 '), '01000000000');
    });

    test('بيحافظ على + في أول الرقم بس', () {
      expect(phoneForClipboard('+20 100 000 0000'), '+201000000000');
      expect(phoneForClipboard('+٢٠١٠٠٠٠٠٠٠٠٠'), '+201000000000');
      expect(phoneForClipboard('0100+000'), '0100000');
    });

    test('بيشيل الحروف وأي علامة تانية', () {
      expect(phoneForClipboard('ت: 01000000000'), '01000000000');
      expect(phoneForClipboard('tel:01000000000'), '01000000000');
    });

    test('فاضي أو من غير أرقام بيرجع نص فاضي', () {
      expect(phoneForClipboard(null), '');
      expect(phoneForClipboard(''), '');
      expect(phoneForClipboard('   '), '');
      expect(phoneForClipboard('مفيش رقم'), '');
      expect(phoneForClipboard('---'), '');
    });

    test('الصفر اللي في الأول مش بيضيع', () {
      expect(phoneForClipboard('٠١٢٣٤٥٦٧٨٩٠'), '01234567890');
    });
  });
}
