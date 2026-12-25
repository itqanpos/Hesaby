// Manual render harness — NOT named *_test.dart, so CI never picks it up.
//
// بيرسم قسم «طباعة بالدرايفر (ويندوز)» على ٣٩٠ عشان يتراجع بالعين:
//
//   flutter test --update-goldens test/manual/windows_printer_section_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/printing/windows_printer_service.dart';
import 'package:hesabi/features/pos/presentation/providers/printer_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/windows_printer_section.dart';

class _MemoryStore implements PrinterSelectionStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? printerName) async => value = printerName;
}

WindowsPrinterService _service({bool empty = false, bool fail = false}) {
  return WindowsPrinterService(
    store: _MemoryStore()..value = empty || fail ? null : 'XP-80C',
    listPrinters: () async {
      if (fail) throw StateError('spooler unavailable');
      if (empty) return const <Printer>[];
      return <Printer>[
        Printer(url: 'XP-80C', name: 'XP-80C', isDefault: true),
        Printer(url: 'EPSON TM-T20', name: 'EPSON TM-T20'),
        Printer(url: 'Microsoft Print to PDF', name: 'Microsoft Print to PDF'),
      ];
    },
    printPdf: (String _, Uint8List __) async => true,
  );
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
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();

  for (final String root in <String>[
    '${Platform.environment['HOME']}/flutter-sdk/flutter',
    '${Platform.environment['HOME']}/flutter-sdk',
    '${Platform.environment['HOME']}/flutter',
  ]) {
    final File icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final FontLoader materialIcons = FontLoader('MaterialIcons');
      materialIcons.addFont(
        icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
      );
      await materialIcons.load();
      break;
    }
  }
}

Future<void> _render(
  WidgetTester tester,
  String name, {
  bool empty = false,
  bool fail = false,
}) async {
  tester.view.physicalSize = const Size(390, 420);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        windowsPrinterServiceProvider
            .overrideWithValue(_service(empty: empty, fail: fail)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: const WindowsPrinterSection(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));

  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('قسم طابعة ويندوز — قايمة الطابعات', (WidgetTester tester) async {
    await _render(tester, 'windows_printer_section_390');
  });

  testWidgets('قسم طابعة ويندوز — مفيش طابعات', (WidgetTester tester) async {
    await _render(tester, 'windows_printer_section_empty_390', empty: true);
  });

  testWidgets('قسم طابعة ويندوز — فشل قراءة الطابعات', (
    WidgetTester tester,
  ) async {
    await _render(tester, 'windows_printer_section_error_390', fail: true);
  });
}
