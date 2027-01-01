// lib/core/printing/app_print_engine.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/pos/data/services/pdf_receipt_builder.dart';
import '../../features/pos/data/services/esc_pos_receipt_builder.dart';
import '../../features/pos/domain/entities/receipt.dart';
import '../../features/settings/domain/entities/print_style_settings.dart';
import '../../features/pos/presentation/providers/printer_providers.dart';
import '../../core/utils/logger.dart';
import './pdf_handoff.dart';
import './windows_printer_service.dart';

class AppPrintEngine {
  final Ref _ref;
  AppPrintEngine(this._ref);

  /// 1️⃣ طباعة حرارية (إيصال)
  Future<bool> printThermal({
    required Receipt receipt,
    required int paperWidthDots,
    Uint8List? logoBytes,
    required PrintStyleSettings style,
    bool pulseDrawer = false,
    BuildContext? context,
  }) async {
    try {
      // ٠️⃣ الويب: مفيش طابعة ESC/POS ولا درايفر ويندوز. المستند اللي بيتسلّم
      // هو ورقة ٨٠ مم بنفس قالب نقطة البيع — المتصفح يطبعها أو ينزّلها.
      // قبل كده كان المسار بيرجع false، فاللي بيطبع على الويب ماكانش بيلاقي
      // غير خيار A4.
      if (kIsWeb) {
        final Uint8List pdf = await PdfReceiptBuilder.build(
          receipt: receipt,
          size: ReceiptPaperSize.mm80,
          style: style,
          logoBytes: logoBytes,
        );
        await handOffPdf(
          bytes: pdf,
          filename:
              'receipt-${receipt.invoiceNumber ?? receipt.saleId}.pdf',
          // الـbuild فوق بقت async، فبنعيد التأكد إن الشاشة لسه موجودة.
          context: context != null && context.mounted ? context : null,
          kind: PdfHandoffKind.invoice,
          paperWidthMm: 80,
        );
        return true;
      }

      // ١️⃣ على ويندوز: لو المستخدم مختار طابعة متسطبة، بنطبع بالدرايفر
      // (spooler) بدل ESC/POS خام — أي طابعة ٨٠ مم تطبع من غير WinUSB.
      // لو مفيش اختيار أو الطابعة اتشالت، بنكمل على المسار الخام زي الأول.
      if (defaultTargetPlatform == TargetPlatform.windows) {
        final Uint8List pdf = await PdfReceiptBuilder.build(
          receipt: receipt,
          size: ReceiptPaperSize.mm80,
          style: style,
          logoBytes: logoBytes,
        );
        final DriverPrintOutcome outcome =
            await _ref.read(windowsPrinterServiceProvider).print(pdf);
        if (outcome == DriverPrintOutcome.sent) {
          if (pulseDrawer) {
            // درج النقود مربوط بالطابعة الحرارية الخام؛ بالدرايفر بنسيب
            // الفتح للمسار الخام لو المستخدم محتاجه.
            AppLogger.info('drawer pulse skipped on driver printing');
          }
          return true;
        }
        if (outcome == DriverPrintOutcome.failed ||
            outcome == DriverPrintOutcome.printerMissing) {
          AppLogger.info('driver print fell back to raw: $outcome');
        }
      }

      // Await the notifier: on a cold start `.valueOrNull` is still null
      // while the saved printer loads.
      final savedPrinter = await _ref.read(savedPrinterProvider.future);
      if (savedPrinter == null) return false;

      final service = _ref.read(printerServiceProvider);
      if (!service.isConnected) {
        final connected = await service.connect(savedPrinter.toDevice());
        if (!connected) return false;
      }

      final bytes = await EscPosReceiptBuilder.build(
        receipt: receipt,
        paperWidthDots: paperWidthDots,
        logoBytes: logoBytes,
        fontScale: style.fontScale,
        fontWeight: style.fontWeight,
        pulseDrawer: pulseDrawer,
      );

      await service.sendBytes(bytes);
      return true;
    } catch (e, s) {
      AppLogger.error('Thermal Print Engine Failed', e, s);
      return false;
    }
  }

  /// 2️⃣ طباعة A4 (فاتورة رسمية)
  ///
  /// ✅ تم استبدال `Printing.layoutPdf` بـ `Printing.sharePdf` لإخفاء حوار
  /// الطباعة الخاص بنظام أندرويد نهائياً. النتيجة: شيت المشاركة (حفظ /
  /// واتساب / بريد / أي تطبيق طباعة يختاره المستخدم).
  Future<bool> printInvoiceA4({
    required Receipt receipt,
    Uint8List? logoBytes,
    required PrintStyleSettings style,
    BuildContext? context,
  }) async {
    try {
      final bytes = await PdfReceiptBuilder.build(
        receipt: receipt,
        size: ReceiptPaperSize.a4,
        style: style,
        logoBytes: logoBytes,
      );

      await handOffPdf(
        bytes: bytes,
        filename: 'invoice-${receipt.invoiceNumber ?? receipt.saleId}.pdf',
        context: context != null && context.mounted ? context : null,
        kind: PdfHandoffKind.invoice,
      );
      return true;
    } catch (e, s) {
      AppLogger.error('A4 Print Engine Failed', e, s);
      return false;
    }
  }

  /// 3️⃣ مشاركة A4
  Future<bool> shareInvoiceA4({
    required Receipt receipt,
    Uint8List? logoBytes,
    required PrintStyleSettings style,
    BuildContext? context,
  }) async {
    try {
      final bytes = await PdfReceiptBuilder.build(
        receipt: receipt,
        size: ReceiptPaperSize.a4,
        style: style,
        logoBytes: logoBytes,
      );

      await handOffPdf(
        bytes: bytes,
        filename: 'invoice-${receipt.invoiceNumber ?? receipt.saleId}.pdf',
        context: context != null && context.mounted ? context : null,
        kind: PdfHandoffKind.invoice,
      );
      return true;
    } catch (e, s) {
      AppLogger.error('A4 Share Engine Failed', e, s);
      return false;
    }
  }

  /// 4️⃣ طباعة تقارير وكشوف (A4 جاهزة)
  ///
  /// ✅ تم استبدال `Printing.layoutPdf` بـ `Printing.sharePdf` لإخفاء حوار
  /// الطباعة الخاص بنظام أندرويد نهائياً.
  Future<bool> printRawPdf({
    required Uint8List bytes,
    required String filename,
    BuildContext? context,
  }) async {
    try {
      await handOffPdf(
        bytes: bytes,
        filename: filename,
        context: context,
      );
      return true;
    } catch (e, s) {
      AppLogger.error('Raw PDF Print Failed', e, s);
      return false;
    }
  }

  /// 5️⃣ مشاركة تقارير وكشوف
  Future<bool> shareRawPdf({
    required Uint8List bytes,
    required String filename,
  }) async {
    try {
      await handOffPdf(bytes: bytes, filename: filename);
      return true;
    } catch (e, s) {
      AppLogger.error('Raw PDF Share Failed', e, s);
      return false;
    }
  }
}

final appPrintEngineProvider = Provider<AppPrintEngine>((ref) {
  return AppPrintEngine(ref);
});
