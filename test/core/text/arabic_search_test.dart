// test/core/text/arabic_search_test.dart
//
// تطبيع البحث العربي + مطابقة الهيكل. الحالات دي هي اللي محمد بيشتكي منها:
// «بسكوت» مش بيلاقي «بسكويت»، و«احمد» مش بيلاقي «أحمد».

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/text/arabic_search.dart';

void main() {
  group('التطبيع', () {
    test('الهمزات كلها بتبقى ألف', () {
      expect(normalizeArabicForSearch('أحمد'), 'احمد');
      expect(normalizeArabicForSearch('إبراهيم'), 'ابراهيم');
      expect(normalizeArabicForSearch('آلة'), 'اله');
    });

    test('التاء المربوطة بتبقى هاء', () {
      expect(normalizeArabicForSearch('مكرونة'), 'مكرونه');
      expect(normalizeArabicForSearch('زبدة'), 'زبده');
    });

    test('الألف المقصورة بتبقى ياء', () {
      expect(normalizeArabicForSearch('شاى'), 'شاي');
      expect(normalizeArabicForSearch('مستشفى'), 'مستشفي');
    });

    test('التشكيل والتطويل بيتشالوا', () {
      expect(normalizeArabicForSearch('سكّر'), 'سكر');
      expect(normalizeArabicForSearch('مُكَسَّرات'), 'مكسرات');
      expect(normalizeArabicForSearch('بســـكويت'), 'بسكويت');
    });

    test('المسافات الزيادة بتتوحّد', () {
      expect(normalizeArabicForSearch('  ارز   بسمتي '), 'ارز بسمتي');
    });

    test('اللاتيني بيتحوّل لحروف صغيرة', () {
      expect(normalizeArabicForSearch('Coca Cola'), 'coca cola');
    });
  });

  group('الهيكل', () {
    test('بسكوت وبسكويت ليهم نفس الهيكل', () {
      expect(
        arabicSearchSkeleton(normalizeArabicForSearch('بسكوت')),
        arabicSearchSkeleton(normalizeArabicForSearch('بسكويت')),
      );
    });

    test('الهيكل بيشيل حروف العلة والمسافات', () {
      expect(arabicSearchSkeleton(normalizeArabicForSearch('أحمد')), 'حمد');
      expect(arabicSearchSkeleton(normalizeArabicForSearch('ارز بسمتي')), 'رزبسمت');
    });
  });

  group('الترتيب', () {
    ArabicMatchRank rank(String name, String query, {String? code}) {
      final ArabicSearchText text = ArabicSearchText(name: name, code: code);
      final String normalized = normalizeArabicForSearch(query);
      return text.rank(normalized, arabicSearchSkeleton(normalized));
    }

    test('من أول الاسم أعلى من أي جزء', () {
      expect(rank('بسكويت شاي', 'بسكويت'), ArabicMatchRank.prefix);
      expect(rank('شاي بسكويت', 'بسكويت'), ArabicMatchRank.contains);
    });

    test('بسكوت بيلاقي بسكويت بالهيكل', () {
      expect(rank('بسكويت شاي', 'بسكوت'), ArabicMatchRank.skeleton);
    });

    test('سكر بيلاقي سكّر (بعد شيل التشكيل يبقى من أول الاسم)', () {
      expect(rank('سكّر ناعم', 'سكر'), ArabicMatchRank.prefix);
      expect(rank('سكر ناعم', 'سكر'), ArabicMatchRank.prefix);
    });

    test('احمد بيلاقي أحمد', () {
      expect(rank('أحمد حسن', 'احمد'), ArabicMatchRank.prefix);
    });

    test('الكود والباركود بيتطابقوا كآخر درجة', () {
      expect(rank('صنف بدون اسم مطابق', '6221', code: '6221031'),
          ArabicMatchRank.code);
    });

    test('اللي مالهوش علاقة مابيتطابقش', () {
      expect(rank('أرز بسمتي', 'شاي'), ArabicMatchRank.none);
    });
  });

  // الحالات اللي طارق شافها على البريفيو (2026-12-21): الكاشير بيكتب بالكيبورد
  // المصري — هاء بدل تاء مربوطة، ياء بدل ألف مقصورة، ألف من غير همزة، وشدة.
  // كلها لازم تلاقي الصنف، والاسم في القاعدة بتبقى بالرسم التاني.
  group('كتابة الكاشير المصري تلاقي رسم القاعدة', () {
    ArabicMatchRank hit(String name, String query) {
      final ArabicSearchText text = ArabicSearchText(name: name);
      final String normalized = normalizeArabicForSearch(query);
      return text.rank(normalized, arabicSearchSkeleton(normalized));
    }

    test('زيت عافيه (هاء) بيلاقي زيت عافية (تاء مربوطة)', () {
      expect(hit('زيت عافية', 'زيت عافيه'), ArabicMatchRank.prefix);
      expect(hit('زيت عافية 700 مل', 'زيت عافيه'), ArabicMatchRank.prefix);
      expect(hit('زيت عافيه', 'زيت عافية'), ArabicMatchRank.prefix);
    });

    test('مصطفي بيلاقي مصطفى والعكس', () {
      expect(hit('مصطفى كامل', 'مصطفي'), ArabicMatchRank.prefix);
      expect(hit('مصطفي', 'مصطفى'), ArabicMatchRank.prefix);
    });

    test('احمد بيلاقي أحمد والعكس', () {
      expect(hit('أحمد', 'احمد'), ArabicMatchRank.prefix);
      expect(hit('احمد', 'أحمد'), ArabicMatchRank.prefix);
    });

    test('سكر بيلاقي سكّر والعكس', () {
      expect(hit('سكّر', 'سكر'), ArabicMatchRank.prefix);
      expect(hit('سكر', 'سكّر'), ArabicMatchRank.prefix);
    });

    test('مسافتين في النص بيلاقوا مسافة واحدة', () {
      expect(hit('زيت عافية', 'زيت  عافية'), ArabicMatchRank.prefix);
      expect(hit('زيت  عافية', 'زيت عافية'), ArabicMatchRank.prefix);
    });

    test('الحروف مختلطة: همزة + تاء + ياء في نفس الاسم', () {
      expect(hit('أرز مصري', 'ارز مصري'), ArabicMatchRank.prefix);
      expect(hit('شاى مصطفى', 'شاي مصطفي'), ArabicMatchRank.prefix);
    });
  });
}
