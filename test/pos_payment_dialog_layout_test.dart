// test/pos_payment_dialog_layout_test.dart
//
// Mohamed wants the new payment flow on the Windows build only: the phone
// version keeps the shape it has today, and the amount is typed in the
// payment-method row on both layouts (one box, never two). The payment sheet
// is one widget shared by both layouts, so these tests pin what each gets.
//
// The gate is the platform, not the window width: shrinking the Windows
// window keeps the Windows shape (in a single column once it gets narrow).

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_dialog.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_widgets.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';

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

/// Runs [body] as if the app were on [platform]. The framework wants the
/// debug override cleared before the test body returns, so it is reset here
/// rather than in a tear-down.
Future<void> _asPlatform(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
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
    await _asPlatform(TargetPlatform.android, () async {
      await _openSheet(tester, size: const Size(390, 844));

      // Same button and same wording as before the desktop work.
      expect(find.text('إتمام البيع'), findsOneWidget);

      // No print switch, no "remaining" row inside the totals card.
      expect(find.byType(PosPrintToggle), findsNothing);
      expect(find.text('المتبقي على العميل'), findsNothing);

      // The previous balance keeps its old label.
      expect(find.text('الرصيد السابق'), findsOneWidget);
      expect(find.text('رصيد سابق ليه'), findsNothing);

      // One amount box, and the remaining shows once — in the totals card's
      // gold row, not in a second banner under the field.
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), '2500');
      await tester.pumpAndSettle();
      expect(find.text('المتبقي على العميل'), findsOneWidget);
      expect(find.textContaining('المتبقي:'), findsNothing);
    });
  });

  testWidgets('desktop sheet adds balances, remaining and the print switch',
      (WidgetTester tester) async {
    await _asPlatform(TargetPlatform.windows, () async {
      await _openSheet(tester, size: const Size(1440, 900));

      expect(find.byType(PosPrintToggle), findsOneWidget);
      expect(find.text('إتمام البيع والطباعة'), findsOneWidget);
      expect(find.text('الرصيد السابق'), findsOneWidget);

      // Exactly one amount box — the one beside the payment method.
      expect(find.byType(TextField), findsOneWidget);

      // Before typing, nothing is owed "after the amount".
      expect(find.text('المتبقي على العميل'), findsNothing);

      await tester.enterText(find.byType(TextField), '2500');
      await tester.pumpAndSettle();

      // The remaining shows once in the totals card, not twice.
      expect(find.text('المتبقي على العميل'), findsOneWidget);
      expect(find.textContaining('المتبقي:'), findsNothing);
    });
  });

  testWidgets('desktop opens as a centred Windows dialog, not a bottom sheet',
      (WidgetTester tester) async {
    await _asPlatform(TargetPlatform.windows, () async {
      await _openSheet(tester, size: const Size(1440, 900));

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);

      final Rect surface = tester.getRect(find
          .descendant(
            of: find.byType(Dialog),
            matching: find.byType(Material),
          )
          .first);

      // 880 wide: room for the balances block and the payment row side by
      // side, and nothing like the narrow sheet the phone gets.
      expect(surface.width, closeTo(880, 1));
      expect(surface.height, lessThanOrEqualTo(760));
      // Centred on the screen with space above it: a modal, not a sheet.
      expect((surface.center.dx - 720).abs(), lessThan(24));
      expect(surface.top, greaterThan(40));
      expect(surface.bottom, lessThan(860));
    });
  });

  testWidgets('phone still opens the bottom sheet it had', (
    WidgetTester tester,
  ) async {
    await _asPlatform(TargetPlatform.android, () async {
      await _openSheet(tester, size: const Size(390, 844));

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
    });
  });

  testWidgets('a wide Android tablet still gets the phone sheet', (
    WidgetTester tester,
  ) async {
    await _asPlatform(TargetPlatform.android, () async {
      await _openSheet(tester, size: const Size(1280, 900));

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(PosPrintToggle), findsNothing);
      expect(find.text('الرصيد السابق'), findsOneWidget);
    });
  });

  testWidgets('shrinking the Windows window keeps the Windows shape', (
    WidgetTester tester,
  ) async {
    // Narrower than the 1024 breakpoint: same Windows dialog, one column.
    await _asPlatform(TargetPlatform.windows, () async {
      await _openSheet(tester, size: const Size(680, 800));

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(PosPrintToggle), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      // One column: the amount box sits under the balances block, not beside.
      final Rect card = tester.getRect(find.byType(PosTotalsCard));
      final Rect field = tester.getRect(find.byType(TextField));
      expect(field.top, greaterThan(card.bottom));
    });
  });
}
