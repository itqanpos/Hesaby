// test/features/pos/pos_payment_gate_test.dart
//
// الدفع ما يبدأش والسطر فيه خانة مكتوب فيها رقم السلة ما قبلتوش.
// الاختبار بيمسك الزرار اللي بيستخدم نفس بوابة الدفع اللي زرار «الدفع» في
// نقطة البيع بيستخدمها، وبيضغطه من غير ما يسلّم الخانة (يعني من غير «تم»)
// — الحالة اللي كان ممكن تعدّي برقم قديم.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_input_issues.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_line_tile.dart';

const PosCartLine _line = PosCartLine(
  productId: 'p1',
  productName: 'أرز',
  unitId: 'u1',
  unitName: 'شيكارة',
  conversionFactor: 1,
  quantity: 1,
  unitPrice: 850,
  // حدود سعر مسجّلة: من 19 ديسمبر الصنف اللي ملوش حدود سعره مقفول في نقطة
  // البيع، والتست ده بيكتب في خانة السعر.
  minSellingPrice: 800,
  maxSellingPrice: 900,
);

/// Whether the payment screen was reached.
class _Payment {
  bool opened = false;
  String? blocked;
}

Future<_Payment> _pumpPos(WidgetTester tester) async {
  final _Payment payment = _Payment();
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Column(
              children: <Widget>[
                PosCartLineTile(
                  line: _line,
                  onSetQuantity: (double _) => true,
                  onSetPrice: (double _) => true,
                  onRemove: () {},
                ),
                Consumer(
                  builder: (BuildContext context, WidgetRef ref, Widget? _) {
                    return TextButton(
                      onPressed: () async {
                        // نفس بوابة الدفع اللي نقطة البيع بتستخدمها.
                        final String? blocked =
                            await PosPaymentGate.blockedReason(
                          unfocus: () => FocusScope.of(context).unfocus(),
                          readIssues: () =>
                              ref.read(posLineInputIssuesProvider),
                        );
                        payment.blocked = blocked;
                        if (blocked == null) payment.opened = true;
                      },
                      child: const Text('الدفع'),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return payment;
}

void main() {
  testWidgets('tapping Pay with a valid line opens the payment',
      (WidgetTester tester) async {
    final _Payment payment = await _pumpPos(tester);

    await tester.tap(find.text('الدفع'));
    await tester.pumpAndSettle();

    expect(payment.opened, isTrue);
    expect(payment.blocked, isNull);
  });

  testWidgets(
      'tapping Pay while the price box holds an unreadable value is refused',
      (WidgetTester tester) async {
    final _Payment payment = await _pumpPos(tester);

    // اللصق من غير «تم»: الخانة فيها «1,250.00» والسلة لسه على 850.
    await tester.enterText(find.byType(TextField).at(1), '1,250.00');
    await tester.pump();

    await tester.tap(find.text('الدفع'));
    await tester.pumpAndSettle();

    expect(payment.opened, isFalse,
        reason: 'مينفعش الفاتورة تتحسب بسعر السلة والسعر الظاهر رقم تاني');
    expect(payment.blocked, isNotNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('tapping Pay while the quantity box holds letters is refused',
      (WidgetTester tester) async {
    final _Payment payment = await _pumpPos(tester);

    await tester.enterText(find.byType(TextField).at(0), 'اثنين');
    await tester.pump();

    await tester.tap(find.text('الدفع'));
    await tester.pumpAndSettle();

    expect(payment.opened, isFalse);
    expect(payment.blocked, isNotNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('fixing the value lets the payment through again',
      (WidgetTester tester) async {
    final _Payment payment = await _pumpPos(tester);

    await tester.enterText(find.byType(TextField).at(1), '1,250.00');
    await tester.pump();
    await tester.tap(find.text('الدفع'));
    await tester.pumpAndSettle();
    expect(payment.opened, isFalse);
    await tester.pump(const Duration(seconds: 5));

    await tester.enterText(find.byType(TextField).at(1), '1250');
    await tester.pump();
    await tester.tap(find.text('الدفع'));
    await tester.pumpAndSettle();

    expect(payment.opened, isTrue);
    expect(payment.blocked, isNull);
  });

  test('the message counts the fields that are wrong', () {
    expect(paymentBlockedReason(const <String, String>{}), isNull);
    expect(
      paymentBlockedReason(const <String, String>{'p1::u1': 'فاصلة'}),
      contains('خانة'),
    );
    expect(
      paymentBlockedReason(const <String, String>{
        'p1::u1': 'فاصلة',
        'p2::u1': 'حروف',
      }),
      contains('2'),
    );
  });
}
