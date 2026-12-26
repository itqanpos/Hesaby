import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/utils/arabic_plural.dart';

String _visits(int n) => arabicPlural(n,
    one: 'زيارة واحدة', two: 'زيارتين', few: 'زيارات', many: 'زيارة');

String _visitNoun(int n) => arabicCountNoun(n,
    one: 'زيارة', two: 'زيارتان', few: 'زيارات', many: 'زيارة');

void main() {
  group('arabicPlural', () {
    test('صفر بياخد صيغة ١١+ — «0 زيارة»', () {
      expect(_visits(0), '0 زيارة');
    });

    test('واحد وتاني من غير رقم', () {
      expect(_visits(1), 'زيارة واحدة');
      expect(_visits(2), 'زيارتين');
    });

    test('٣ لـ١٠ جمع', () {
      expect(_visits(3), '3 زيارات');
      expect(_visits(10), '10 زيارات');
    });

    test('١١ وطالع مفرد — «24 زيارة»', () {
      expect(_visits(11), '11 زيارة');
      expect(_visits(24), '24 زيارة');
      expect(_visits(100), '100 زيارة');
    });
  });

  group('arabicCountNoun', () {
    test('بيدي الاسم بس عشان الرقم في خانة لوحده', () {
      expect(_visitNoun(3), 'زيارات');
      expect(_visitNoun(10), 'زيارات');
      expect(_visitNoun(24), 'زيارة');
      expect(_visitNoun(100), 'زيارة');
    });
  });
}
