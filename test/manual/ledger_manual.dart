// Manual render harness — NOT named *_test.dart, so CI never runs it.
//
//   flutter test test/manual/ledger_manual.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/accounting/domain/entities/gl_account.dart';
import 'package:hesabi/features/accounting/domain/entities/ledger.dart';
import 'package:hesabi/features/accounting/presentation/widgets/ledger_table.dart';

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

ThemeData _cairoTheme() {
  final ThemeData base = AppTheme.light();
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Cairo'),
  );
}

Money _m(double v) => Money.fromDouble(v);

Ledger _ledger() {
  final List<LedgerRow> rows = <LedgerRow>[
    LedgerRow(
      date: DateTime(2026, 12, 2),
      entryNo: 5388,
      sourceType: 'sale',
      memo: 'فاتورة بيع #1042 — عميل نقدي',
      debit: _m(1250),
      credit: Money.zero,
      running: _m(1250),
    ),
    LedgerRow(
      date: DateTime(2026, 12, 5),
      entryNo: 5391,
      sourceType: 'customer_payment',
      memo: 'تحصيل من عميل — أحمد',
      debit: _m(400),
      credit: Money.zero,
      running: _m(1650),
    ),
    LedgerRow(
      date: DateTime(2026, 12, 9),
      entryNo: 5402,
      sourceType: 'expense',
      memo: 'مصروف كهرباء',
      debit: Money.zero,
      credit: _m(300),
      running: _m(1350),
    ),
  ];
  return Ledger(
    rows: rows,
    totalDebit: _m(1650),
    totalCredit: _m(300),
    closing: _m(1350),
    normalSide: GlNormalSide.debit,
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('جدول دفتر الأستاذ بعرض 390', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 1200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final GlobalKey boundaryKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _cairoTheme(),
        locale: const Locale('ar'),
        home: RepaintBoundary(
          key: boundaryKey,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: LedgerTable(ledger: _ledger()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary = boundaryKey.currentContext!
          .findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/ledger-table-390.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });

  testWidgets('جدول دفتر الأستاذ على عرض واسع', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 700);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final GlobalKey boundaryKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _cairoTheme(),
        locale: const Locale('ar'),
        home: RepaintBoundary(
          key: boundaryKey,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: LedgerTable(ledger: _ledger()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary = boundaryKey.currentContext!
          .findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/ledger-table-wide.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
