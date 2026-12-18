// Manual render harness — NOT named *_test.dart.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/accounting/domain/entities/unposted_cash.dart';
import 'package:hesabi/features/accounting/presentation/pages/accounting_hub_page.dart';
import 'package:hesabi/features/accounting/presentation/providers/accounting_providers.dart';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();
  final File icons = File(
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('كارت الحركات بلا قيد', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
        onListen: (Object? args, MockStreamHandlerEventSink sink) {},
      ),
    );
    tester.view.physicalSize = const Size(780, 900);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          unpostedCashProvider.overrideWith(
            (Ref ref) async => <UnpostedCashRow>[
              UnpostedCashRow(
                sourceType: 'customer_payment',
                movements: 18,
                amount: Money.fromDouble(41250),
              ),
              UnpostedCashRow(
                sourceType: 'supplier_payment',
                movements: 12,
                amount: Money.fromDouble(19800),
              ),
            ],
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light().copyWith(
            textTheme: AppTheme.light().textTheme.apply(fontFamily: 'Cairo'),
          ),
          locale: const Locale('ar'),
          home: RepaintBoundary(
            key: key,
            child: const Directionality(
              textDirection: TextDirection.rtl,
              child: AccountingHubPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final Object? err = tester.takeException();
    if (err != null) {
      // ignore: avoid_print
      print('RENDER ISSUE: $err');
    }

    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/unposted-cash-card-390.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
