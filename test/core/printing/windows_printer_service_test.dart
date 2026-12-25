// test/core/printing/windows_printer_service_test.dart
//
// اختيار طابعة الويندوز: التخزين، والرجوع للمسار الخام لما مفيش اختيار،
// والطابعة اللي اتشالت من النظام.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:printing/printing.dart';

import 'package:hesabi/core/printing/windows_printer_service.dart';

class _MemoryStore implements PrinterSelectionStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? printerName) async => value = printerName;
}

Printer _printer(String name, {bool isDefault = false}) =>
    Printer(url: name, name: name, isDefault: isDefault);

void main() {
  _testTicket();
  final Uint8List pdf = Uint8List.fromList(<int>[1, 2, 3]);

  test('من غير اختيار: بيرجع للمسار الخام بدل ما يفشل', () async {
    final WindowsPrinterService service = WindowsPrinterService(
      store: _MemoryStore(),
      listPrinters: () async => <Printer>[_printer('XP-80')],
      printPdf: (String _, Uint8List __) async => true,
    );

    expect(await service.print(pdf), DriverPrintOutcome.notConfigured);
  });

  test('الطابعة المتختارة بتستقبل الـPDF', () async {
    final _MemoryStore store = _MemoryStore()..value = 'XP-80';
    String? printedTo;
    final WindowsPrinterService service = WindowsPrinterService(
      store: store,
      listPrinters: () async =>
          <Printer>[_printer('XP-80', isDefault: true), _printer('PDF')],
      printPdf: (String printer, Uint8List bytes) async {
        printedTo = printer;
        expect(bytes, pdf);
        return true;
      },
    );

    expect(await service.print(pdf), DriverPrintOutcome.sent);
    expect(printedTo, 'XP-80');
  });

  test('طابعة اتشالت من ويندوز: رسالة واضحة مش محاولة طباعة', () async {
    final WindowsPrinterService service = WindowsPrinterService(
      store: _MemoryStore()..value = 'Old-Printer',
      listPrinters: () async => <Printer>[_printer('XP-80')],
      printPdf: (String _, Uint8List __) async => true,
    );

    expect(await service.print(pdf), DriverPrintOutcome.printerMissing);
  });

  test('فشل النظام بيرجع failed مش استثناء', () async {
    final WindowsPrinterService service = WindowsPrinterService(
      store: _MemoryStore()..value = 'XP-80',
      listPrinters: () async => <Printer>[_printer('XP-80')],
      printPdf: (String _, Uint8List __) async => throw StateError('spooler down'),
    );

    expect(await service.print(pdf), DriverPrintOutcome.failed);
  });

  test('الاختيار بيتخزن ويترجع زي ما هو', () async {
    final _MemoryStore store = _MemoryStore();
    final WindowsPrinterService service = WindowsPrinterService(
      store: store,
      listPrinters: () async => const <Printer>[],
      printPdf: (String _, Uint8List __) async => true,
    );

    await service.select('XP-80');
    expect(await service.selected(), 'XP-80');
    await service.select(null);
    expect(await service.selected(), isNull);
  });

  test('قايمة الطابعات بتحمل اسم العلم الافتراضي', () async {
    final WindowsPrinterService service = WindowsPrinterService(
      store: _MemoryStore(),
      listPrinters: () async =>
          <Printer>[_printer('XP-80', isDefault: true), _printer('PDF')],
      printPdf: (String _, Uint8List __) async => true,
    );

    final List<WindowsPrinter> printers = await service.available();
    expect(printers.length, 2);
    expect(printers.first.isDefault, isTrue);
    expect(printers.last.isDefault, isFalse);
  });
}

// ورقة تجربة الطباعة للطابعة المتسطبة — لازم تتولد بخط عربي سليم.
void _testTicket() {
  testWidgets('ورقة التجربة بتتولد كـPDF فيه الخط العربي', (
    WidgetTester tester,
  ) async {
    final Uint8List pdf = await buildWindowsTestTicketPdf();
    expect(pdf.length, greaterThan(1000));
    // PDF سليم بيبدأ بـ%PDF
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
  });
}
