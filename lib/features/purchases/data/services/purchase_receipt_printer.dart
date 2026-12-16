// lib/features/purchases/data/services/purchase_receipt_printer.dart

import 'dart:typed_data';


import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../pos/data/services/printer_service.dart';
import '../../../pos/data/services/thermal_pdf_printer.dart';
import '../../../pos/domain/entities/printer_device.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/purchase_receipt.dart';
import 'pdf_purchase_receipt_builder.dart';
import '../../../../core/printing/pdf_handoff.dart';
import 'package:flutter/widgets.dart';

/// Contract for printing or sharing a purchase receipt.
abstract interface class PurchaseReceiptPrinter {
  bool get isSupported;

  Future<bool> printReceipt({
    required PurchaseReceipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    BuildContext? context,
  });

  Future<bool> shareReceipt({
    required PurchaseReceipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
  });
}

/// Default [PurchaseReceiptPrinter] backed by the `printing` package.
///
/// **Updates:**
/// * Replaced `Printing.layoutPdf` with `Printing.sharePdf` to avoid the
///   Android system print dialog.
/// * Removed unused `package:pdf/pdf.dart` import.
class PurchaseReceiptPrinterImpl implements PurchaseReceiptPrinter {
  const PurchaseReceiptPrinterImpl({this.savedPrinter, this.printerService});

  /// الطباعة المباشرة محتاجة الطابعة اللي المستخدم حفظها في التطبيق.
  /// من غيرها `printReceipt` بترجع `false` بدل ما تفتح شيت المشاركة.
  final Future<SavedPrinter?> Function()? savedPrinter;
  final PrinterService? printerService;

  @override
  bool get isSupported => true;

  @override
  Future<bool> printReceipt({
    required PurchaseReceipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    BuildContext? context,
  }) async {
    // «اطبع» معناها اطبع على طابعة التطبيق، مش شيت مشاركة.
    //
    // الباج اللي محمد لقاه: الزر ده كان بينادي `handOffPdf`، واللي على
    // الأندرويد بيفتح شيت المشاركة. يعني «طباعة فاتورة مشتريات» مكانت
    // بتطبع خالص.
    final Future<SavedPrinter?> Function()? lookup = savedPrinter;
    final PrinterService? service = printerService;
    if (lookup == null || service == null) {
      return false;
    }
    if (size == ReceiptPaperSize.a4) {
      return false;
    }

    try {
      final Uint8List bytes = await PdfPurchaseReceiptBuilder.build(
        receipt: receipt,
        size: size,
        style: style,
        logoBytes: logoBytes,
      );

      return await ThermalPdfPrinter(
        savedPrinter: lookup,
        printerService: service,
      ).printPdf(
        pdfBytes: bytes,
        paperWidthDots: size == ReceiptPaperSize.mm58 ? 384 : 576,
      );
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> shareReceipt({
    required PurchaseReceipt receipt,
    ReceiptPaperSize size = ReceiptPaperSize.mm80,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    BuildContext? context,
  }) async {
    try {
      final Uint8List bytes = await PdfPurchaseReceiptBuilder.build(
        receipt: receipt,
        size: size,
        style: style,
        logoBytes: logoBytes,
      );

      await handOffPdf(
        bytes: bytes,
        filename: _fileNameFor(receipt),
        context: context,
        kind: PdfHandoffKind.purchaseInvoice,
      );

      return true;
    } on Object {
      return false;
    }
  }

  static String _fileNameFor(PurchaseReceipt receipt) {
    final String suffix =
        receipt.invoiceNumber?.trim().isNotEmpty == true
            ? receipt.invoiceNumber!.trim()
            : receipt.purchaseId;
    return 'purchase-$suffix.pdf';
  }
}
