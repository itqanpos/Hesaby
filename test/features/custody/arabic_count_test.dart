// test/features/custody/arabic_count_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/utils/arabic_count.dart';

void main() {
  test('products follow the Arabic plural forms', () {
    expect(arabicCount(0, ArabicNoun.product), '0 صنف');
    expect(arabicCount(1, ArabicNoun.product), 'صنف واحد');
    expect(arabicCount(2, ArabicNoun.product), 'صنفين');
    expect(arabicCount(3, ArabicNoun.product), '3 أصناف');
    expect(arabicCount(10, ArabicNoun.product), '10 أصناف');
    expect(arabicCount(11, ArabicNoun.product), '11 صنفًا');
    expect(arabicCount(99, ArabicNoun.product), '99 صنفًا');
    expect(arabicCount(100, ArabicNoun.product), '100 صنف');
  });

  test('units use their own forms', () {
    expect(arabicCount(1, ArabicNoun.unit), 'وحدة واحدة');
    expect(arabicCount(2, ArabicNoun.unit), 'وحدتين');
    expect(arabicCount(5, ArabicNoun.unit), '5 وحدات');
    expect(arabicCount(15, ArabicNoun.unit), '15 وحدة');
  });

  test('a fractional quantity keeps the singular noun', () {
    expect(arabicQuantity(2.5, ArabicNoun.unit), '2.5 وحدة');
    expect(arabicQuantity(2.0, ArabicNoun.unit), 'وحدتين');
  });
}
