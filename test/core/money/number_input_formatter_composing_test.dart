// خانة المبلغ في شيت الدفع كانت مش بتقبل كتابة على الويب بلوحة عربية.
// السبب: الـformatter بيعيد بناء القيمة من غير `composing`، فأي حرف لسه
// بيتكوّن (IME) بيتلغي وما بيتثبتش. الاختبار بيثبت إن التكوين بيتساب، وإن
// التطبيع لسه بيحصل بعد ما التكوين يخلص.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/number_input_formatter.dart';

void main() {
  const PasteSafeNumberInputFormatter formatter =
      PasteSafeNumberInputFormatter();

  test('الحرف اللي لسه بيتكوّن بيتساب زي ما هو', () {
    const TextEditingValue composing = TextEditingValue(
      text: '٢',
      selection: TextSelection.collapsed(offset: 1),
      composing: TextRange(start: 0, end: 1),
    );
    final TextEditingValue out =
        formatter.formatEditUpdate(TextEditingValue.empty, composing);
    expect(out.text, '٢');
    expect(out.composing, const TextRange(start: 0, end: 1),
        reason: 'مسح التكوين بيلغي الحرف على الويب');
  });

  test('بعد ما التكوين يخلص الرقم بيتطبّع لاتيني', () {
    final TextEditingValue out = formatter.formatEditUpdate(
      const TextEditingValue(text: '٢'),
      const TextEditingValue(
        text: '٢٥',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    expect(out.text, '25');
  });

  test('الأرقام اللاتينية بتفضل زي ما هي', () {
    final TextEditingValue out = formatter.formatEditUpdate(
      const TextEditingValue(text: '1'),
      const TextEditingValue(
        text: '12.5',
        selection: TextSelection.collapsed(offset: 4),
      ),
    );
    expect(out.text, '12.5');
  });
}
