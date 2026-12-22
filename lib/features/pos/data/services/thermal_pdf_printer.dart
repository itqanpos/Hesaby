// lib/features/pos/data/services/thermal_pdf_printer.dart

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:printing/printing.dart' show PdfRaster, Printing;

import '../../../../core/utils/logger.dart';
import '../../domain/entities/printer_device.dart';
import 'cash_drawer.dart';
import 'esc_pos_receipt_builder.dart';
import 'printer_service.dart';

/// يطبع **أي PDF** على الطابعة الحرارية اللي المستخدم حفظها في التطبيق.
///
/// ليه راستر مش ESC/POS نصي: فاتورة المشتريات والكشوف والتقارير مالهاش نموذج
/// نصي، ومكتوبة PDF بس. فبنرسمها صورة بنفس مقاس ورق الطابعة، ونبعت الصورة
/// كـESC/POS raster. النتيجة إن كل المستندات بتطبع على **نفس** الطابعة اللي
/// نقطة البيع بتطبع عليها، بدل ما كل مستند يحتاج builder لوحده.
///
/// الـdpi محسوب من عرض الورق عشان الصورة تطلع أقل من عرض رأس الطابعة بترة
/// واحدة على الأقل (صورة أعرض من الرأس بتطلع مقطوعة).
class ThermalPdfPrinter {
  const ThermalPdfPrinter({
    required this.savedPrinter,
    required this.printerService,
    this.pulseDrawer = false,
  });

  final Future<SavedPrinter?> Function() savedPrinter;
  final PrinterService printerService;

  /// نبضة درج النقود بعد الطباعة. بتتحط للمرتجع بس (قرار محمد: المرتجع بيفتح
  /// الدرج زي البيع). الكشوف والتقارير وفاتورة المشتريات مابيفتحوهوش.
  final bool pulseDrawer;

  /// عرض رأس الطابعة بالنقط: 576 لـ80 مم و384 لـ58 مم.
  static int dpiForWidth(int paperWidthDots) =>
      paperWidthDots == 384 ? 168 : 182;

  /// نفس تركيب البافر: النبضة آخر حاجة بعد الصورة. مفصولة عشان تتختبر
  /// من غير طابعة ولا PDF.
  static List<int> withPulse(List<int> payload, bool pulseDrawer) =>
      pulseDrawer
          ? <int>[...payload, ...CashDrawer.kickBytes]
          : payload;

  Future<bool> printPdf({
    required Uint8List pdfBytes,
    required int paperWidthDots,
  }) async {
    try {
      final SavedPrinter? saved = await savedPrinter();
      if (saved == null) {
        return false;
      }

      if (!printerService.isConnected) {
        final bool connected = await printerService.connect(saved.toDevice());
        if (!connected) {
          return false;
        }
      }

      final List<int> payload = <int>[];
      final double dpi = dpiForWidth(paperWidthDots).toDouble();
      await for (final PdfRaster raster
          in Printing.raster(pdfBytes, dpi: dpi)) {
        final ui.Image image = await raster.toImage();
        payload.addAll(await EscPosReceiptBuilder.encodeRasterImage(image));
      }

      if (payload.isEmpty) {
        return false;
      }

      await printerService.sendBytes(withPulse(payload, pulseDrawer));
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('Thermal PDF print failed', error, stackTrace);
      return false;
    }
  }
}
