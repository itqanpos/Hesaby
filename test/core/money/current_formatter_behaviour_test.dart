// test/core/money/current_formatter_behaviour_test.dart
//
// توثيق سلوك الفلتر القديم اللي خانات المبالغ والكميات بتستخدمه، بالقياس مش
// بالتخمين. الأرقام اللي تحت كلها اتقاست بتشغيل
// `FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))` على النص المدخل.
//
// الغرض: لو حد عدّل الفلتر بعدين، الاختبار ده يورّيه بالظبط إيه اللي كان
// بيحصل قبل التعديل، وإيه اللي لازم يفضل زي ما هو (المدخل النضيف).

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

String _applyCurrentFormatter(String input, {bool allowNegative = false}) {
  final TextInputFormatter formatter = FilteringTextInputFormatter.allow(
    allowNegative ? RegExp(r'[0-9.\-]') : RegExp(r'[0-9.]'),
  );
  return formatter
      .formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(
          text: input,
          selection: TextSelection.collapsed(offset: input.length),
        ),
      )
      .text;
}

void main() {
  group('what the current filter actually does', () {
    test('clean Latin input passes through unchanged', () {
      expect(_applyCurrentFormatter('1250'), '1250');
      expect(_applyCurrentFormatter('1250.50'), '1250.50');
      expect(_applyCurrentFormatter('  12.50  '), '12.50');
    });

    test('Arabic-Indic digits are erased', () {
      expect(_applyCurrentFormatter('١٢٥٠'), '');
      expect(_applyCurrentFormatter('١٢٥٠٫٥٠'), '');
      expect(_applyCurrentFormatter('۱۲۵۰'), '');
    });

    test('a comma after a space turns 1250.50 into 125050', () {
      expect(_applyCurrentFormatter('1 250,50'), '125050');
      expect(_applyCurrentFormatter('12,50'), '1250');
      expect(_applyCurrentFormatter('1.250,50'), '1.25050');
    });

    test('a thousands comma happens to survive when a dot follows it', () {
      expect(_applyCurrentFormatter('1,250.00'), '1250.00');
    });

    test('a negative sign is dropped, turning the value positive', () {
      expect(_applyCurrentFormatter('-12.50'), '12.50');
      expect(_applyCurrentFormatter('-12.50', allowNegative: true), '-12.50');
    });

    test('two dots pass the filter even though they are not a number', () {
      expect(_applyCurrentFormatter('1250.5.5'), '1250.5.5');
    });
  });
}
