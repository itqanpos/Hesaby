// lib/features/pos/data/services/thermal_pdf_printer.dart

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:printing/printing.dart' show PdfRaster, Printing;

import '../../../../core/printing/windows_printer_service.dart';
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
/// **الورق اللي طالع رموز (باج 2026-12-31):** فاتورة الشراء وكشف الحساب
/// والتقارير وتقرير الوردية طلعوا رموز على الطابعة الحرارية، وإيصال نقطة
/// البيع على نفس الجهاز بيطبع عربي صح. الفرق إن الإيصال بيرسم صورة صغيرة
/// وبيبعت بايتات ESC/POS **مسبوقة بـESC @**، إنما المستندات كانت بتترستر
/// من الـPDF في صورة طويلة (١٥٠٠–٣٠٠٠ سطر) وتتبعت كأمر `GS v 0` واحد.
/// الطابعات الرخيصة ليها سقف لارتفاع الصورة في الأمر الواحد: فوق السقف
/// بتقرا باقي البايتات كنص، فبتطلع حروف ورموز (@CC C C).
///
/// الإصلاح: الصورة بتتقسم شرايح بارتفاع [kMaxRasterRows] سطر، وكل شريحة
/// بتتبعت في أمر `GS v 0` لوحدها، والبافر بيتركّب بـ
/// `EscPosReceiptBuilder.compose` — نفس تهيئة وقطع إيصال نقطة البيع بالحرف.
///
/// **ويندوز استثناء تاني:** على ويندوز مفيش WinUSB والطابعة متسطبة بدرايفر،
/// والدرايفر بيقرا ESC/POS الخام كنص. إيصال نقطة البيع سليم هناك لأنه بيمر
/// على `AppPrintEngine.printThermal` اللي بيبعت PDF للدرايفر. فبقى كل مستند
/// حراري يمشي على نفس القاعدة: ويندوز → الدرايفر بالـPDF، غير كده → راستر
/// ESC/POS.
///
/// الـdpi محسوب من عرض الورق عشان الصورة تطلع أقل من عرض رأس الطابعة بترة
/// واحدة على الأقل (صورة أعرض من الرأس بتطلع مقطوعة).
class ThermalPdfPrinter {
  const ThermalPdfPrinter({
    required this.savedPrinter,
    required this.printerService,
    this.pulseDrawer = false,
    this.windowsPrinter,
  });

  /// أقصى ارتفاع لصورة واحدة في أمر `GS v 0` واحد.
  ///
  /// ٢٥٥ هو السقف اللي كل طابعات ESC/POS بتقبله؛ فوقه الطابعة بتقرا باقي
  /// البايتات كنص فبتطلع رموز. الإيصال القصير مش بيتأثر (شريحة واحدة).
  static const int kMaxRasterRows = 255;

  final Future<SavedPrinter?> Function() savedPrinter;
  final PrinterService printerService;

  /// نبضة درج النقود بعد الطباعة. بتتحط للمرتجع بس (قرار محمد: المرتجع بيفتح
  /// الدرج زي البيع). الكشوف والتقارير وفاتورة المشتريات مابيفتحوهوش.
  final bool pulseDrawer;

  /// خدمة الطباعة بالدرايفر على ويندوز. اختيارية عشان تتستر في الاختبارات؛
  /// من غيرها بنبني واحدة بتقرا الطابعة المتختارة من إعدادات التطبيق.
  final WindowsPrinterService? windowsPrinter;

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
      // ويندوز: الطابعة متسطبة، والدرايفر هو اللي بيفهم الورق.
      if (defaultTargetPlatform == TargetPlatform.windows) {
        return await _printWithDriver(pdfBytes);
      }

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

      final List<int> raster = <int>[];
      final double dpi = dpiForWidth(paperWidthDots).toDouble();
      await for (final PdfRaster page
          in Printing.raster(pdfBytes, dpi: dpi)) {
        final ui.Image image = await page.toImage();
        raster.addAll(await encodeBanded(image));
        image.dispose();
      }

      if (raster.isEmpty) {
        return false;
      }

      // نفس تركيب إيصال نقطة البيع: ESC @ ثم الصور ثم تغذية وقطع،
      // والدرج لو المستند نقدي.
      await printerService.sendBytes(
        EscPosReceiptBuilder.compose(raster: raster, pulseDrawer: pulseDrawer),
      );
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('Thermal PDF print failed', error, stackTrace);
      return false;
    }
  }

  /// يحوّل صورة الصفحة لأوامر ESC/POS raster، شريحة ورا شريحة.
  ///
  /// الشريحة الواحدة [kMaxRasterRows] سطر على الأكثر. مفصولة عن
  /// `printPdf` عشان تتختبر من غير طابعة ولا PDF.
  static Future<List<int>> encodeBanded(ui.Image image) async {
    final List<int> out = <int>[];
    final double width = image.width.toDouble();
    for (int top = 0; top < image.height; top += kMaxRasterRows) {
      final int remaining = image.height - top;
      final int rows = remaining < kMaxRasterRows ? remaining : kMaxRasterRows;

      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final ui.Canvas canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(0, top.toDouble(), width, rows.toDouble()),
        ui.Rect.fromLTWH(0, 0, width, rows.toDouble()),
        ui.Paint(),
      );
      final ui.Picture picture = recorder.endRecording();
      final ui.Image band = await picture.toImage(image.width, rows);
      picture.dispose();

      out.addAll(await EscPosReceiptBuilder.encodeRasterImage(band));
      band.dispose();
    }
    return out;
  }

  /// ويندوز: الدرايفر بيطبع الـPDF على الطابعة المتختارة في إعدادات التطبيق.
  ///
  /// مفيش رجوع لـESC/POS هنا: ده هو نفسه اللي بيطلع رموز على ويندوز.
  /// والنبضة بتتخطى لأن الدرج مربوط بالمسار الخام (زي `AppPrintEngine`).
  Future<bool> _printWithDriver(Uint8List pdfBytes) async {
    try {
      final WindowsPrinterService service = windowsPrinter ??
          WindowsPrinterService(
            store: const PrefsPrinterSelectionStore(),
          );
      final DriverPrintOutcome outcome = await service.print(pdfBytes);
      if (outcome == DriverPrintOutcome.sent) {
        return true;
      }
      AppLogger.warning('Windows driver print unavailable: $outcome');
      return false;
    } on Object catch (error, stackTrace) {
      AppLogger.error('Windows driver print failed', error, stackTrace);
      return false;
    }
  }
}
