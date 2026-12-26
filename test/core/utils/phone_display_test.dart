import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/utils/phone_copy.dart';

void main() {
  group('phoneForDisplay', () {
    test('بيلف الرقم بعزل LTR عشان الأجزاء ما تترجعش', () {
      expect(phoneForDisplay('0100 123 4567'), '\u20660100 123 4567\u2069');
    });

    test('الشرطات كمان بتفضل في مكانها', () {
      expect(phoneForDisplay('0100-123-4567'), '\u20660100-123-4567\u2069');
    });

    test('نص فاضي بيرجع فاضي من غير عزل', () {
      expect(phoneForDisplay(''), '');
      expect(phoneForDisplay('   '), '');
      expect(phoneForDisplay(null), '');
    });

    test('الرقم الدولي بعلامة + بيفضل زي ما هو', () {
      expect(phoneForDisplay('+20 100 123 4567'), '\u2066+20 100 123 4567\u2069');
    });

    test('المسافات الزايدة حوالين الرقم بتتشال', () {
      expect(phoneForDisplay('  01001234567  '), '\u206601001234567\u2069');
    });
  });
}
