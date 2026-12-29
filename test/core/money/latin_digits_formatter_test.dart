// test/core/money/latin_digits_formatter_test.dart
//
// خانة الأرقام على ويندوز بلوحة عربي: الرقم لازم يوصل صح مهما كانت اللوحة
// بعتت إيه، والأرقام العربية والفارسية بتتحوّل لاتيني.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/input/physical_digit_key.dart';
import 'package:hesabi/core/money/latin_digits_formatter.dart';

String _apply(
  TextInputFormatter formatter,
  String oldText,
  String newText,
) {
  final TextEditingValue out = formatter.formatEditUpdate(
    TextEditingValue(
      text: oldText,
      selection: TextSelection.collapsed(offset: oldText.length),
    ),
    TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    ),
  );
  return out.text;
}

void main() {
  setUp(PhysicalDigitKey.reset);
  tearDown(PhysicalDigitKey.reset);

  const LatinDigitsFormatter formatter = LatinDigitsFormatter();

  group('الأرقام العربية والفارسية', () {
    test('أرقام عربية بتتحوّل لاتيني', () {
      expect(_apply(formatter, '', '١٢٥٠'), '1250');
      expect(_apply(formatter, '١٢٥٠', '١٢٥٠٫٥٠'), '1250.50');
    });

    test('أرقام فارسية بتتحوّل لاتيني', () {
      expect(_apply(formatter, '', '۱۲۵۰'), '1250');
    });

    test('الأرقام اللاتينية بتفضل زي ما هي', () {
      expect(_apply(formatter, '12', '12.5'), '12.5');
    });
  });

  group('لوحة الكيبورد العربية على ويندوز', () {
    test('الحرف اللي جاي من زرار رقم بيتحوّل للرقم', () {
      PhysicalDigitKey.record('1');
      expect(_apply(formatter, '', 'ع'), '1');
    });

    test('الرمز اللي جاي من زرار رقم بيتحوّل للرقم', () {
      PhysicalDigitKey.record('2');
      expect(_apply(formatter, '1', '1('), '12');
    });

    test('حرف من غير زرار رقم بيتشال زي الأول', () {
      expect(_apply(formatter, '', 'ع'), '');
    });

    test('الرقم بيتقرا مرة واحدة بس', () {
      PhysicalDigitKey.record('3');
      expect(_apply(formatter, '', 'ع'), '3');
      expect(_apply(formatter, '3', '3ع'), '3');
    });
  });

  group('فلترة الخانة', () {
    test('فاصلة عشرية واحدة بس', () {
      expect(_apply(formatter, '1.2', '1.2.'), '1.2');
    });

    test('أرقام بعد الفاصلة محدودة لو الخانة طلبت', () {
      const LatinDigitsFormatter two = LatinDigitsFormatter(maxDecimals: 2);
      expect(_apply(two, '1.23', '1.234'), '1.23');
    });

    test('السالب ممنوع افتراضيًا ومسموح لما يتطلب', () {
      expect(_apply(formatter, '', '-5'), '5');
      const LatinDigitsFormatter negative =
          LatinDigitsFormatter(allowNegative: true);
      expect(_apply(negative, '', '-5'), '-5');
    });

    test('حروف زيادة بتعدّي (رقم تليفون)', () {
      const LatinDigitsFormatter phone = LatinDigitsFormatter(
        allowDecimal: false,
        extraCharacters: '+ ',
      );
      expect(_apply(phone, '', '+2010'), '+2010');
    });
  });
}
