// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the real payment dialog at phone width and at Windows widths with a
// fixture, so the layouts can be eyeballed side by side:
//
//   flutter test --update-goldens test/manual/pos_payment_render_manual.dart
//
// PNGs land in test/manual/goldens/.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_dialog.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_bottom_panel.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

/// A customer who already owes 240.00 from earlier invoices.
const PosCart _cart = PosCart(
  customerId: 'c1',
  customerName: 'منى عبد الرحمن',
  customerBalance: 240,
  lines: <PosCartLine>[
    PosCartLine(
      productId: 'p1',
      productName: 'أرز مصري 5 كيلو',
      unitId: 'u1',
      unitName: 'شيكارة',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 850,
    ),
    PosCartLine(
      productId: 'p2',
      productName: 'زيت عافية 1 لتر',
      unitId: 'u2',
      unitName: 'زجاجة',
      conversionFactor: 1,
      quantity: 3,
      unitPrice: 310,
    ),
  ],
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

Widget _app(Widget home) {
  return ProviderScope(
    overrides: <Override>[
      posCartProvider.overrideWith(() => _FakeCart(_cart)),
      posTotalsProvider.overrideWithValue(_totals),
      maxDiscountPercentProvider.overrideWithValue(10),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      // The real app is RTL; without localisation delegates MaterialApp would
      // fall back to LTR, including for the payment sheet's overlay.
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    ),
  );
}

Widget _opener() {
  return Scaffold(
    backgroundColor: const Color(0xFFF7F7F7),
    body: Builder(
      builder: (BuildContext context) => Center(
        child: TextButton(
          onPressed: () => showPosPaymentDialog(context: context),
          child: const Text('فتح الدفع'),
        ),
      ),
    ),
  );
}

/// Runs [body] as if the app were on [platform]. The framework wants the
/// debug override cleared before the test body returns.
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

Future<void> _openSheet(
  WidgetTester tester, {
  required Size size,
  String? amount,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(_app(_opener()));
  await tester.tap(find.text('فتح الدفع'));
  await tester.pumpAndSettle();

  if (amount != null) {
    await tester.enterText(find.byType(TextField).first, amount);
    await tester.pumpAndSettle();
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('phone sheet — unchanged', (WidgetTester tester) async {
    await _asPlatform(TargetPlatform.android, () async {
      await _openSheet(tester, size: const Size(390, 844), amount: '2500');

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hesaby_payment_sheet_mobile.png'),
      );
    });
  });

  testWidgets('windows dialog — empty, balances first', (
    WidgetTester tester,
  ) async {
    await _asPlatform(TargetPlatform.windows, () async {
      await _openSheet(tester, size: const Size(1200, 900));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hesaby_payment_sheet_desktop_empty.png'),
      );
    });
  });

  testWidgets('windows dialog — amount typed, remaining shown', (
    WidgetTester tester,
  ) async {
    await _asPlatform(TargetPlatform.windows, () async {
      await _openSheet(tester, size: const Size(1200, 900), amount: '2500');

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hesaby_payment_sheet_desktop_typed.png'),
      );
    });
  });

  testWidgets('windows dialog on a 1366x768 laptop', (
    WidgetTester tester,
  ) async {
    await _asPlatform(TargetPlatform.windows, () async {
      await _openSheet(tester, size: const Size(1366, 768), amount: '2500');

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hesaby_payment_dialog_windows_1366.png'),
      );
    });
  });

  testWidgets('windows dialog — credit sale', (WidgetTester tester) async {
    await _asPlatform(TargetPlatform.windows, () async {
      await _openSheet(tester, size: const Size(1200, 900));
      await tester.tap(find.text('آجل'));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hesaby_payment_dialog_windows_credit.png'),
      );
    });
  });

  testWidgets('windows dialog in a small window — single column', (
    WidgetTester tester,
  ) async {
    await _asPlatform(TargetPlatform.windows, () async {
      await _openSheet(tester, size: const Size(680, 800), amount: '2500');

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hesaby_payment_dialog_windows_narrow.png'),
      );
    });
  });

  testWidgets('phone sale footer — no amount box', (WidgetTester tester) async {
    await _asPlatform(TargetPlatform.android, () async {
      tester.view.physicalSize = const Size(390, 520);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _app(
          const Scaffold(
            backgroundColor: Color(0xFFF7F7F7),
            body: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[PosBottomPanel()],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hesaby_pos_footer_mobile.png'),
      );
    });
  });
}
