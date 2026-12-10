// test/pos_payment_dialog_layout_test.dart
//
// Mohamed wants the new payment flow on the Windows/desktop build only: the
// phone version keeps the shape it has today. The payment sheet is one widget
// shared by both layouts, so these tests pin which parts each layout gets.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_dialog.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_widgets.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cash_received_field.dart';

const PosCart _cart = PosCart(
  customerId: 'c1',
  customerName: 'منى عبد الرحمن',
  customerBalance: 240,
);

const PosTotals _totals = PosTotals(
  lineCount: 3,
  subtotal: 2653.83,
  discount: 0,
  taxAmount: 150,
  total: 2803.83,
);

class _FakeCart extends PosCartNotifier {
  _FakeCart(this._initial);

  final PosCart _initial;

  @override
  PosCart build() => _initial;
}

Future<void> _openSheet(WidgetTester tester, {required Size size}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        posCartProvider.overrideWith(() => _FakeCart(_cart)),
        posTotalsProvider.overrideWithValue(_totals),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => showPosPaymentDialog(context: context),
                child: const Text('فتح الدفع'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('فتح الدفع'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('phone sheet keeps its old shape', (WidgetTester tester) async {
    await _openSheet(tester, size: const Size(390, 844));

    // Same button, same wording as before the desktop work.
    expect(find.text('إتمام البيع'), findsOneWidget);

    // No print switch, no amount box of its own, no "remaining" line inside
    // the totals card.
    expect(find.byType(PosPrintToggle), findsNothing);
    expect(find.byType(PosCashReceivedField), findsNothing);
    expect(find.text('المتبقي على العميل'), findsNothing);

    // The previous balance keeps its old label.
    expect(find.text('الرصيد السابق'), findsOneWidget);
    expect(find.text('رصيد سابق ليه'), findsNothing);

    // The remaining amount still shows in the indicator, as it always did.
    expect(find.textContaining('المتبقي:'), findsOneWidget);
  });

  testWidgets('desktop sheet shows balances, remaining and the print switch',
      (WidgetTester tester) async {
    await _openSheet(tester, size: const Size(1440, 900));

    expect(find.byType(PosPrintToggle), findsOneWidget);
    expect(find.text('إتمام البيع والطباعة'), findsOneWidget);
    expect(find.text('الرصيد السابق'), findsOneWidget);

    // The amount received sits in the sheet, under the balance block.
    expect(find.byType(PosCashReceivedField), findsOneWidget);
    expect(find.text('المبلغ المستلم'), findsOneWidget);

    // Remaining appears once an amount is typed.
    await tester.enterText(find.byType(TextField).first, '2500');
    await tester.pumpAndSettle();
    expect(find.text('المتبقي على العميل'), findsOneWidget);
  });
}
