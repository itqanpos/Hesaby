// lib/core/printing/windows_printer_service.dart
//
// طباعة الويندوز عن طريق درايفر الطابعة بدل WinUSB.
//
// على ويندوز، الطباعة الحرارية الخام (ESC/POS على USB) بتحتاج WinUSB، وده
// مش متاح على كل جهاز كاشير. البديل: نستخدم الطابعة **المتسطبة** في ويندوز
// ونبعت لها الـPDF بتاع الفاتورة عن طريق الـspooler — أي طابعة ٨٠ مم
// (USB أو شبكة) بتطبع من غير أي تعريف إضافي.
//
// المسار الخام ESC/POS بيفضل موجود كخيار تاني؛ الخدمة دي بتضيف مسار تالت
// ما بيلغيش اللي موجود.

import 'dart:typed_data';

import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// طابعة متسطبة على ويندوز.
class WindowsPrinter {
  const WindowsPrinter({required this.name, required this.isDefault});

  final String name;
  final bool isDefault;

  @override
  String toString() => 'WindowsPrinter($name${isDefault ? ', default' : ''})';
}

/// تخزين اختيار الطابعة — مفصول عن المنصة عشان يتستر.
abstract interface class PrinterSelectionStore {
  Future<String?> read();
  Future<void> write(String? printerName);
}

class PrefsPrinterSelectionStore implements PrinterSelectionStore {
  const PrefsPrinterSelectionStore();

  static const String _key = 'hesaby.print.windows_printer.v1';

  @override
  Future<String?> read() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? value = prefs.getString(_key);
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  @override
  Future<void> write(String? printerName) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? value = printerName?.trim();
    if (value == null || value.isEmpty) {
      await prefs.remove(_key);
      return;
    }
    await prefs.setString(_key, value);
  }
}

/// نتيجة محاولة الطباعة بالدرايفر.
enum DriverPrintOutcome {
  /// اتبعتت للطابعة.
  sent,

  /// مفيش طابعة متختارة — التطبيق بيرجع للمسار الخام.
  notConfigured,

  /// الطابعة المتختارة مش موجودة (اتشالت من ويندوز).
  printerMissing,

  /// فشل من النظام.
  failed,
}

class WindowsPrinterService {
  WindowsPrinterService({
    required this.store,
    Future<List<Printer>> Function()? listPrinters,
    Future<bool> Function(String printer, Uint8List bytes)? printPdf,
  })  : _listPrinters = listPrinters ?? Printing.listPrinters,
        _printPdf = printPdf ?? _defaultPrint;

  final PrinterSelectionStore store;
  final Future<List<Printer>> Function() _listPrinters;
  final Future<bool> Function(String printer, Uint8List bytes) _printPdf;

  /// الطابعات المتسطبة على الجهاز.
  Future<List<WindowsPrinter>> available() async {
    final List<Printer> printers = await _listPrinters();
    return printers
        .map((Printer p) => WindowsPrinter(name: p.name, isDefault: p.isDefault))
        .toList(growable: false);
  }

  Future<String?> selected() => store.read();

  Future<void> select(String? printerName) => store.write(printerName);

  /// بيبعت الـPDF للطابعة المتختارة.
  Future<DriverPrintOutcome> print(Uint8List pdfBytes) async {
    final String? name = await store.read();
    if (name == null) return DriverPrintOutcome.notConfigured;

    final List<WindowsPrinter> printers;
    try {
      printers = await available();
    } on Object {
      return DriverPrintOutcome.failed;
    }
    if (!printers.any((WindowsPrinter p) => p.name == name)) {
      return DriverPrintOutcome.printerMissing;
    }

    try {
      final bool ok = await _printPdf(name, pdfBytes);
      return ok ? DriverPrintOutcome.sent : DriverPrintOutcome.failed;
    } on Object {
      return DriverPrintOutcome.failed;
    }
  }

  static Future<bool> _defaultPrint(String printer, Uint8List bytes) async {
    return Printing.directPrintPdf(
      printer: Printer(url: printer, name: printer),
      onLayout: (PdfPageFormat format) async => bytes,
    );
  }
}
