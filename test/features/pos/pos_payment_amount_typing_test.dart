// خانة المبلغ في نافذة دفع نقطة البيع: كل حرف لازم يوصل.
//
// طارق (٢٥ ديسمبر، بيلد 1548): الخانة فاضية، ضغط عليها وكتب 300 حرف حرف،
// اللي وصل للخانة «3» بس — والفاتورة اتحفظت مدفوعة 3.00 ومتبقي 297.00.
//
// التست بيعيد نفس الشيء: ضغطة على الخانة، وبعدها كل حرف بيتحط لوحده مع
// rebuild بين كل حرف (زي ما `_updateAmount` بيعمل setState). لو الخانة
// بتفقد التركيز أو الـcontroller بيتعمل من جديد، التست هيسقط.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_entry.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_widgets.dart';

class _Host extends StatefulWidget {
  const _Host({required this.entry});
  final PosPaymentEntry entry;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  double amount = 0;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Column(
          children: <Widget>[
            PosPaymentEntryCard(
              entry: widget.entry,
              index: 0,
              canRemove: false,
              enabled: true,
              onMethodChanged: (String _) {},
              onAmountChanged: (String v) {
                setState(() {
                  amount = double.tryParse(v) ?? 0;
                });
              },
              onRemove: () {},
              // زي النافذة: النص المساعد بيظهر ويختفي مع أول رقم.
              amountHelper: amount <= 0.01 ? 'اكتب المبلغ' : null,
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  testWidgets('٣ أرقام بسرعة على خانة الدفع: كلهم بيوصلوا', (WidgetTester tester) async {
    final PosPaymentEntry entry = PosPaymentEntry(method: PosPaymentMethod.cash, amount: 0);
    addTearDown(entry.dispose);

    await tester.pumpWidget(_Host(entry: entry));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    for (final String text in <String>['3', '30', '300']) {
      tester.testTextInput.enterText(text);
      await tester.pump();
    }

    expect(entry.controller.text, '300');
  });
}
