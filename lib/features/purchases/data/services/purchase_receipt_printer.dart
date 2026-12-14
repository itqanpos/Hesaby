// lib/features/purchases/data/services/purchase_receipt_printer.dart

import 'dart:typed_data';


import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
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
  const PurchaseReceiptPrinterImpl();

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
    try {
      final Uint8List bytes = await PdfPurchaseReceiptBuilder.build(
        receipt: receipt,
        size: size,
        style: style,
        logoBytes: logoBytes,
      );

      // ✅ تم استبدال layoutPdf بـ sharePdf لإخفاء حوار الطباعة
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
