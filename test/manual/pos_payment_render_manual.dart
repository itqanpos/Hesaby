// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the POS sale screen footer and the payment sheet's real widgets with
// a fixture, so the approved payment flow can be eyeballed before merging:
//
//   flutter test --update-goldens test/manual/pos_payment_render_manual.dart
//
// PNGs land in test/manual/goldens/.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/network/supabase_client_provider.dart';
import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_entry.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_widgets.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cash_received_field.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_pay_button.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_totals_bar.dart';
import 'package:hesabi/shared/widgets/app_button.dart';

/// A customer who already owes 240.00 from earlier invoices.
const PosCart _cartWithBalance = PosCart(
  customerId: '2',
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

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;

  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  // Material icons live in the Flutter SDK, not in the app bundle.
  final String flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/sdk/flutter';
  final File icons = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
    await materialIcons.load();
  }
}

Widget _app({
  required Widget child,
  double cashReceived = 0,
  PosCart cart = _cartWithBalance,
}) {
  return ProviderScope(
    overrides: <Override>[
      supabaseClientProvider.overrideWithValue(null),
      isOnlineProvider.overrideWithValue(true),
      posCartProvider.overrideWith(() => _FakeCart(cart)),
      posTotalsProvider.overrideWithValue(_totals),
      posCashReceivedProvider.overrideWith((ref) => cashReceived),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF7F7F7),
          appBar: AppBar(title: const Text('نقطة البيع')),
          body: child,
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('POS sale footer — cash received + change',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(760, 900);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        cashReceived: 3000,
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            PosTotalsBar(),
            PosCashReceivedField(),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SizedBox(height: 56, child: PosPayButton()),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_pos_cash_received.png'),
    );
  });

  testWidgets('Payment sheet — balances, remaining, print button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(760, 1500);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: _PaymentSheetPreview(
            paid: 2500,
            remaining: 543.83,
            printChecked: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_payment_sheet_print.png'),
    );
  });

  testWidgets('Payment sheet — print off, exact payment',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(760, 1500);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: _PaymentSheetPreview(
            paid: 3043.83,
            remaining: 0,
            printChecked: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_payment_sheet_noprint.png'),
    );
  });
}

class _PaymentSheetPreview extends StatelessWidget {
  const _PaymentSheetPreview({
    required this.paid,
    required this.remaining,
    required this.printChecked,
  });

  final double paid;
  final double remaining;
  final bool printChecked;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final PosPaymentEntry entry =
        PosPaymentEntry(method: PosPaymentMethod.cash, amount: paid);

    return SingleChildScrollView(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('الدفع', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            const PosCustomerRow(customerName: 'منى عبد الرحمن'),
            const SizedBox(height: 12),
            PosTotalsCard(
              saleTotal: 2803.83,
              customerBalance: 240,
              hasCustomer: true,
              paidAmount: paid,
              remaining: remaining,
            ),
            const SizedBox(height: 16),
            Text('طرق الدفع', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            PosPaymentEntryCard(
              entry: entry,
              index: 0,
              canRemove: false,
              enabled: true,
              onMethodChanged: (String _) {},
              onAmountChanged: (String _) {},
              onRemove: () {},
            ),
            const SizedBox(height: 8),
            PosRemainingIndicator(
              remaining: remaining,
              overpay: 0,
              totalPaid: paid,
              hasNoDue: false,
              hasCustomer: true,
            ),
            const SizedBox(height: 20),
            PosPrintToggle(
              value: printChecked,
              enabled: true,
              onChanged: (bool _) {},
            ),
            const SizedBox(height: 10),
            AppButton(
              label: printChecked ? 'إتمام البيع والطباعة' : 'دفع',
              icon: printChecked
                  ? Icons.print_outlined
                  : Icons.check_circle_outline,
              expanded: true,
              size: AppButtonSize.large,
              onPressed: () {},
            ),
            const SizedBox(height: 8),
            Text(
              'مثال: الرصيد السابق 240.00 + الفاتورة 2,803.83 = '
              '${AppFormatters.money(3043.83)}',
              style: theme.textTheme.labelSmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
