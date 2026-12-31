// lib/features/pos/data/services/receipt_printer.dart

import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/utils/logger.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/printer_device.dart';
import '../../domain/entities/receipt.dart';
import 'esc_pos_receipt_builder.dart';
import 'pdf_receipt_builder.dart';
import 'printer_service.dart';

/// Contract for printing or sharing a POS receipt via PDF.
abstract interface class ReceiptPrinter {
  bool get isSupported;

  Future<bool> printReceipt({
    required Receipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    BuildContext? context,
  });

  Future<bool> previewReceipt({
    required Receipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
  });

  Future<bool> shareReceipt({
    required Receipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
  });
}

/// Default [ReceiptPrinter] backed by the `printing` package.
///
/// **Updates:**
/// * Replaced `Printing.layoutPdf` with `Printing.sharePdf` to avoid the
///   Android system print dialog.
/// * Removed unused `package:pdf/pdf.dart` import.
/// Looks up the printer the shop saved in the app (بلوتوث / USB).
typedef SavedPrinterLookup = Future<SavedPrinter?> Function();

class ReceiptPrinterImpl implements ReceiptPrinter {
  const ReceiptPrinterImpl({this.savedPrinter, this.printerService});

  /// الطباعة المباشرة محتاجة الطابعة اللي المستخدم حفظها في التطبيق.
  /// من غيرها `printReceipt` بترجع `false` بدل ما تفتح شيت المشاركة.
  final SavedPrinterLookup? savedPrinter;
  final PrinterService? printerService;

  @override
  bool get isSupported => true;

  @override
  Future<bool> printReceipt({
    required Receipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    BuildContext? context,
  }) async {
    // «اطبع» معناها اطبع. مش تفتح شيت المشاركة.
    //
    // قبل كده `printReceipt` و`shareReceipt` كانوا نفس الجسم بالحرف: الاتنين
    // بينادوا `handOffPdf`، واللي على الأندرويد بيفتح شيت المشاركة. فكل شاشة
    // فيها زرار «طباعة» كانت بتشارك في السر.
    //
    // دلوقتي: ESC/POS على الطابعة المحفوظة في التطبيق (نفس الطابعة اللي
    // نقطة البيع بتطبع عليها). مفيش طابعة أو فشل الإرسال → `false`، والشاشة
    // اللي بتنادي تقول للمستخدم السبب وتعرض له «مشاركة» كاختيار صريح.
    final SavedPrinterLookup? lookup = savedPrinter;
    final PrinterService? service = printerService;
    if (lookup == null || service == null) {
      return false;
    }

    // الـA4 مش مقاس حراري: مفيش طابعة إيصالات تطبعه.
    if (size == ReceiptPaperSize.a4) {
      return false;
    }

    try {
      final SavedPrinter? saved = await lookup();
      if (saved == null) {
        return false;
      }

      if (!service.isConnected) {
        final bool connected = await service.connect(saved.toDevice());
        if (!connected) {
          return false;
        }
      }

      final List<int> bytes = await EscPosReceiptBuilder.build(
        receipt: receipt,
        paperWidthDots: size == ReceiptPaperSize.mm58 ? 384 : 576,
        logoBytes: logoBytes,
        fontScale: style.fontScale,
        fontWeight: style.fontWeight,
      );
      await service.sendBytes(bytes);
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('Thermal receipt print failed', error, stackTrace);
      return false;
    }
  }

  @override
  Future<bool> previewReceipt({
    required Receipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    BuildContext? context,
  }) async {
    // In this version, preview delegates to print, which opens the OS
    // share sheet. The WYSIWYG preview is handled elsewhere
    // (e.g., thermal_return_preview for returns).
    return printReceipt(
      receipt: receipt,
      size: size,
      style: style,
      logoBytes: logoBytes,
    );
  }

  @override
  Future<bool> shareReceipt({
    required Receipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    BuildContext? context,
  }) async {
    try {
      final Uint8List bytes = await PdfReceiptBuilder.build(
        receipt: receipt,
        size: size,
        style: style,
        logoBytes: logoBytes,
      );

      await handOffPdf(
        bytes: bytes,
        filename: _fileNameFor(receipt),
        context: context,
        kind: PdfHandoffKind.invoice,
        // على الويب: ورقة ٨٠ مم بمقاس صفحتها، مش صورة الشاشة على A4.
        paperWidthMm: size.rollWidthMm,
      );

      return true;
    } on Object {
      return false;
    }
  }

  static String _fileNameFor(Receipt receipt) {
    final String suffix = receipt.invoiceNumber?.trim().isNotEmpty == true
        ? receipt.invoiceNumber!.trim()
        : receipt.saleId;
    return 'receipt-$suffix.pdf';
  }
}
