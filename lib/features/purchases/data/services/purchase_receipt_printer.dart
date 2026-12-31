// lib/features/purchases/data/services/purchase_receipt_printer.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';

import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/utils/logger.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../pos/data/services/printer_service.dart';
import '../../../pos/data/services/thermal_pdf_printer.dart';
import '../../../pos/domain/entities/printer_device.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/purchase_receipt.dart';
import 'esc_pos_purchase_receipt_builder.dart';
import 'pdf_purchase_receipt_builder.dart';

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

/// Default [PurchaseReceiptPrinter].
///
/// **طباعة فاتورة الشراء** بتمشي على نفس قاعدة إيصال نقطة البيع:
///
/// * **أندرويد (وغيره):** نفس صورة المعاينة بالحرف — `ThermalPurchasePreview`
///   بترسم بـ[EscPosPurchaseReceiptBuilder]، فبنبعت نفس الصورة ESC/POS.
///   قبل كده كانت بترستر الـPDF: صورة طويلة في أمر `GS v 0` واحد، والطابعة
///   بتطلعها رموز (شوف `ThermalPdfPrinter`).
/// * **ويندوز:** الطابعة متسطبة بدرايفر والدرايفر بيقرا ESC/POS الخام كنص،
///   فالـPDF هو اللي بيتبعت للدرايفر عن طريق [ThermalPdfPrinter].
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
    final Future<SavedPrinter?> Function()? lookup = savedPrinter;
    final PrinterService? service = printerService;
    if (lookup == null || service == null) {
      return false;
    }
    if (size == ReceiptPaperSize.a4) {
      return false;
    }

    final int widthDots = size == ReceiptPaperSize.mm58 ? 384 : 576;

    try {
      // ويندوز: الـPDF للدرايفر.
      if (defaultTargetPlatform == TargetPlatform.windows) {
        final Uint8List pdf = await PdfPurchaseReceiptBuilder.build(
          receipt: receipt,
          size: size,
          style: style,
          logoBytes: logoBytes,
        );
        return await ThermalPdfPrinter(
          savedPrinter: lookup,
          printerService: service,
        ).printPdf(pdfBytes: pdf, paperWidthDots: widthDots);
      }

      // غير كده: صورة الإيصال زي المعاينة، ESC/POS خام.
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

      final List<int> bytes = await EscPosPurchaseReceiptBuilder.build(
        receipt: receipt,
        paperWidthDots: widthDots,
        logoBytes: logoBytes,
        fontScale: style.fontScale,
        fontWeight: style.fontWeight,
      );
      await service.sendBytes(bytes);
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('Purchase receipt print failed', error, stackTrace);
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
