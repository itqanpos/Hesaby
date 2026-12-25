// test/core/printing/pdf_isolated_yaa_test.dart
//
// الياء المنفصلة كانت بتختفي من المطبوع: «شاي العروسة» بتطبع «شا العروسة».
// الـshaper في مكتبة `pdf` بيبعت U+064A والخط بيرسم له جليف غلط، فبنحوّل
// الشكل المنفصل لكود الجليف المنفصل اللي الخط عنده فعلًا.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/printing/pdf_shared_components.dart';

/// الجليف المنفصل للياء في خط Cairo.
const String isolatedYaa = '\uFEF0';
const String yaa = '\u064A';

void main() {
  String norm(String value) => PdfSharedFormat.norm(value);

  group('الياء المنفصلة بتتحول لشكلها المنفصل', () {
    for (final String word in <String>[
      'شاي',
      'أرز مصري',
      'وادي',
      'شاي العروسة',
      'كرتونة شاي',
    ]) {
      test('«$word»', () {
        expect(norm(word), contains(isolatedYaa));
        expect(norm(word), isNot(contains(yaa)));
      });
    }

    test('«شاي العروسة» بالتحديد', () {
      expect(norm('شاي العروسة'), 'شا$isolatedYaa العروسة');
    });
  });

  group('الياء الموصولة ما اتكسرتش', () {
    // الياء هنا موصولة باللي قبلها (ن/م/ت/ز…) → شكل نهائي أو متوسط، وسليمة.
    for (final String word in <String>['علي', 'ني', 'بيت', 'ياسمين', 'زيت', 'دكاني', 'مياه']) {
      test('«$word»', () {
        expect(norm(word), contains(yaa));
        expect(norm(word), isNot(contains(isolatedYaa)));
      });
    }
  });

  group('حالات حدّية', () {
    test('الياء لوحدها', () {
      expect(norm(yaa), isolatedYaa);
    });

    test('ياء بعد رقم مش منفصلة', () {
      // «2ي» — الرقم مش حرف عربي، فالياء منفصلة.
      expect(norm('2$yaa'), contains(isolatedYaa));
    });

    test('نص من غير ياء ما اتغيرش', () {
      expect(norm('أرز'), 'أرز');
      expect(norm('سكر'), 'سكر');
    });

    test('الأرقام العربية والفواصل زي ما هي', () {
      expect(norm('شاي ٢٥ ج'), 'شا$isolatedYaa 25 ج');
    });
  });
}
