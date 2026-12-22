// lib/features/pos/data/services/cash_drawer_service.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/logger.dart';
import '../../domain/entities/printer_device.dart';
import '../../presentation/providers/printer_providers.dart';
import 'cash_drawer.dart';
import 'printer_service.dart';

/// نتيجة محاولة فتح الدرج — الشاشة اللي بتنادي هي اللي بتقرر تقول إيه.
enum CashDrawerOpenResult { opened, noPrinter, connectFailed, sendFailed }

/// فتح درج النقود من الطابعة المحفوظة في التطبيق.
///
/// مفيش استثناء بيطلع من هنا: كل فشل بيرجع كقيمة، عشان الطباعة نفسها
/// متتأثرش لو الدرج مش موصول أو الطابعة مش بتسمع.
abstract final class CashDrawerService {
  static Future<CashDrawerOpenResult> open(WidgetRef ref) async {
    SavedPrinter? saved;
    try {
      // Await the notifier: on a cold start `.valueOrNull` is still null
      // while the saved printer loads.
      saved = await ref.read(savedPrinterProvider.future);
    } on Object catch (error, stackTrace) {
      AppLogger.error('تعذّرت قراءة الطابعة المحفوظة', error, stackTrace);
      return CashDrawerOpenResult.noPrinter;
    }
    if (saved == null) return CashDrawerOpenResult.noPrinter;

    final PrinterService service = ref.read(printerServiceProvider);
    try {
      if (!service.isConnected) {
        final bool connected = await service.connect(saved.toDevice());
        if (!connected) return CashDrawerOpenResult.connectFailed;
      }
      await service.sendBytes(CashDrawer.kickBytes);
      return CashDrawerOpenResult.opened;
    } on Object catch (error, stackTrace) {
      AppLogger.error('تعذّر إرسال نبضة الدرج', error, stackTrace);
      return CashDrawerOpenResult.sendFailed;
    }
  }
}
