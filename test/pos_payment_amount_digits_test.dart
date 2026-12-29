// test/pos_payment_amount_digits_test.dart
//
// خانة المبلغ في شيت الدفع: الكتابة بالأرقام العربية (٠١٢٣) لازم توصل «100»،
// والكتابة بلوحة عربي على ويندوز (حرف جاي من زرار رقم) لازم توصل الرقم برضه.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/input/physical_digit_key.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_entry.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_widgets.dart';

Widget _host(PosPaymentEntry entry, ValueChanged<String> onChanged) {
  return MaterialApp(
    home: Scaffold(
      body: PosPaymentEntryCard(
        entry: entry,
        index: 0,
        canRemove: false,
        enabled: true,
        onMethodChanged: (_) {},
        onAmountChanged: onChanged,
        onRemove: () {},
      ),
    ),
  );
}

void main() {
  setUp(PhysicalDigitKey.reset);
  tearDown(PhysicalDigitKey.reset);

  testWidgets('أرقام عربية في خانة المبلغ بتبقى 100', (WidgetTester tester) async {
    final PosPaymentEntry entry = PosPaymentEntry(method: 'cash', amount: 0);
    String last = '';
    await tester.pumpWidget(_host(entry, (String v) => last = v));

    await tester.enterText(find.byType(TextField), '١٠٠');
    await tester.pump();

    expect(entry.controller.text, '100');
    expect(last, '100');
    expect(double.tryParse(entry.controller.text), 100);
    entry.dispose();
  });

  testWidgets('حرف جاي من زرار رقم في خانة المبلغ بيتحوّل للرقم',
      (WidgetTester tester) async {
    final PosPaymentEntry entry = PosPaymentEntry(method: 'cash', amount: 0);
    await tester.pumpWidget(_host(entry, (_) {}));

    // الكاشير داس «1»، واللوحة العربية بعتت «ع».
    PhysicalDigitKey.record('1');
    await tester.enterText(find.byType(TextField), 'ع');
    await tester.pump();

    expect(entry.controller.text, '1');
    entry.dispose();
  });
}
