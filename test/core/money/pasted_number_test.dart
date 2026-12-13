// test/core/money/pasted_number_test.dart
//
// الفلتر الجديد: بيحوّل الحروف الرقمية بأمان، وبيبلّغ عن الفاصل الغامض بدل ما
// يخمّنه. المدخل النضيف بيفضل زي الفلتر القديم بالحرف، والمستخدم بيكتب وبيعدّل
// عادي.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/number_input_formatter.dart';
import 'package:hesabi/core/money/pasted_number.dart';

String _paste(String input, {bool allowNegative = false}) =>
    _apply(PasteSafeNumberInputFormatter(allowNegative: allowNegative), input);

String _apply(TextInputFormatter formatter, String input) => formatter
    .formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(
        text: input,
        selection: TextSelection.collapsed(offset: input.length),
      ),
    )
    .text;

void main() {
  group('digits in both scripts', () {
    test('Arabic-Indic digits become Latin digits', () {
      expect(_paste('١٢٥٠'), '1250');
      expect(_paste('١٢٥٠٫٥٠'), '1250.50');
    });

    test('Persian digits become Latin digits', () {
      expect(_paste('۱۲۵۰'), '1250');
    });

    test('a clean Latin value is untouched', () {
      expect(_paste('1250.50'), '1250.50');
    });
  });

  group('ambiguous separators are reported, never guessed', () {
    test('a comma keeps the text as pasted and reports it', () {
      expect(_paste('1,250.00'), '1,250.00',
          reason: 'الفاصلة بتفضل ظاهرة عشان المستخدم يشوفها ويصلّحها');
      final PastedNumber read = readPastedNumber('1,250.00');
      expect(read.issue, NumberPasteIssue.groupingComma);
      expect(read.message, isNotNull);
    });

    test('the 100x case is not silently converted', () {
      expect(_paste('1 250,50'), '1 250,50');
      // الفاصلة أخطر من المسافة، فالتنبيه بيركّز عليها.
      expect(readPastedNumber('1 250,50').issue, NumberPasteIssue.groupingComma);
      expect(readPastedNumber('1 250').issue, NumberPasteIssue.space);
    });

    test('a negative sign is reported instead of being dropped', () {
      expect(_paste('-12.50'), '-12.50');
      expect(readPastedNumber('-12.50').issue, NumberPasteIssue.negativeSign);
    });

    test('a negative sign is allowed where the field accepts it', () {
      expect(_paste('-12.50', allowNegative: true), '-12.50');
      expect(
        readPastedNumber('-12.50', allowNegative: true).issue,
        NumberPasteIssue.none,
      );
    });

    test('two decimal points are reported', () {
      expect(_paste('1250.5.5'), '1250.5.5');
      expect(
        readPastedNumber('1250.5.5').issue,
        NumberPasteIssue.multipleDecimalPoints,
      );
    });

    test('letters and currency symbols are reported', () {
      expect(readPastedNumber('1250 ج.م').issue,
          NumberPasteIssue.unknownCharacters);
      expect(readPastedNumber('EGP 1250').issue,
          NumberPasteIssue.unknownCharacters);
    });
  });

  group('typing and editing keep working', () {
    test('typing digit by digit ends with the typed value', () {
      String text = '';
      for (final String char in <String>['1', '2', '5', '0', '.', '5']) {
        text = _apply(
          const PasteSafeNumberInputFormatter(),
          '$text$char',
        );
      }
      expect(text, '1250.5');
    });

    test('deleting back to empty stays empty', () {
      expect(_apply(const PasteSafeNumberInputFormatter(), ''), '');
    });

    test('replacing a selection with a clean number works', () {
      const TextInputFormatter formatter = PasteSafeNumberInputFormatter();
      final TextEditingValue out = formatter.formatEditUpdate(
        const TextEditingValue(
          text: '999',
          selection: TextSelection(baseOffset: 0, extentOffset: 3),
        ),
        const TextEditingValue(
          text: '250.75',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );
      expect(out.text, '250.75');
    });
  });

  group('no precision or rounding is introduced', () {
    test('four decimals stay four decimals', () {
      expect(_paste('0.0001'), '0.0001');
      expect(_paste('١٢٣٤٫٥٦٧٨'), '1234.5678');
    });

    test('a trailing dot is kept while the user is typing', () {
      expect(_paste('1250.'), '1250.');
    });
  });
}
