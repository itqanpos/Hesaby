// Manual render harness — NOT named *_test.dart, so CI never picks it up.
//   flutter test --update-goldens test/manual/balance_sheet_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/accounting/domain/entities/accounting_reports.dart';
import 'package:hesabi/features/accounting/presentation/pages/balance_sheet_page.dart';
import 'package:hesabi/features/accounting/presentation/providers/accounting_providers.dart';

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
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();

  final File icons = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader mi = FontLoader('MaterialIcons');
    mi.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await mi.load();
  }
}

BalanceSheetRow _row(BalanceSection s, String code, String name, double amount) =>
    BalanceSheetRow(
      section: s,
      code: code,
      name: name,
      amount: Money.fromDouble(amount),
    );

final BalanceSheet _sheet = BalanceSheet(
  asOf: DateTime(2026, 12, 21),
  rows: <BalanceSheetRow>[
    _row(BalanceSection.asset, '1101', 'النقدية بالخزنة', 214500),
    _row(BalanceSection.asset, '1102', 'البنك — حساب جاري', 380000),
    _row(BalanceSection.asset, '1201', 'العملاء (مدينون)', 486100),
    _row(BalanceSection.asset, '1301', 'المخزون', 204000),
    _row(BalanceSection.liability, '2101', 'الموردون (دائنون)', 402300),
    _row(BalanceSection.liability, '2201', 'مصروفات مستحقة', 68000),
    _row(BalanceSection.liability, '2301', 'سلف موظفين', 42000),
    _row(BalanceSection.equity, '3101', 'رأس المال', 600000),
    _row(BalanceSection.equity, '3201', 'أرباح محتجزة', 172300),
  ],
);

void main() {
  setUpAll(_loadFonts);

  testWidgets('balance sheet — mobile', (WidgetTester tester) async {
    // AppShell بيسمع على حالة الشبكة — مفيش بلوجن في التست.
    const MethodChannel connectivity =
        MethodChannel('dev.fluttercommunity.plus/connectivity');
    const EventChannel connectivityStatus =
        EventChannel('dev.fluttercommunity.plus/connectivity_status');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(connectivity, (MethodCall call) async {
      if (call.method == 'check') {
        return <String>['wifi'];
      }
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      connectivityStatus,
      MockStreamHandler.inline(
        onListen: (Object? args, MockStreamHandlerEventSink sink) =>
            sink.success(<String>['wifi']),
      ),
    );

    tester.view.physicalSize = const Size(390, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          balanceSheetProvider.overrideWith(
            (Ref ref, DateTime asOf) async => _sheet,
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: BalanceSheetPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/balance_sheet_mobile.png'),
    );
  });
}
