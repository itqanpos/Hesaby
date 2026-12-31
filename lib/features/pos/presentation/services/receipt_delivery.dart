// lib/features/pos/presentation/services/receipt_delivery.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../../shared/printing/paper_size_resolver.dart';
import '../../data/services/pdf_receipt_builder.dart';
import '../../data/services/receipt_printer.dart';
import '../../domain/entities/receipt.dart';

/// مشاركة وحفظ إيصال البيع — مكان واحد للاتنين.
///
/// قبل كده كان المنطق جوه `PosReceiptDialog` (معاينة الإيصال)، والمعاينة
/// خرجت من المسار العادي بعد الطباعة المباشرة. الكارت الجديد بعد البيع
/// محتاج نفس الحاجتين، فاتنقلوا هنا بدل ما يتكرروا.
abstract final class ReceiptDelivery {
  static const ReceiptPrinter _printer = ReceiptPrinterImpl();

  static PrintStyleSettings _style(WidgetRef ref) {
    final settings = ref.read(companySettingsProvider).valueOrNull;
    return settings == null
        ? const PrintStyleSettings.defaults()
        : PrintStyleSettings.fromCompanySettings(settings);
  }

  /// مقاس الإيصال على الجهاز ده — وعلى الويب ٨٠ مم دايماً (A4 اختيار
  /// صريح من ديالوج الطباعة، مش إعداد جهاز).
  static ReceiptPaperSize _size(WidgetRef ref) => resolvedReceiptSize(ref);

  /// مشاركة الإيصال كملف PDF عبر شيت المشاركة العادي (واتساب، بريد، أي
  /// تطبيق). المستخدم بيختار واتساب بنفسه — قرار محمد: مفيش فتح محادثة
  /// على رقم العميل من داخل التطبيق.
  static Future<bool> share(WidgetRef ref, Receipt receipt) {
    return _printer.shareReceipt(
      receipt: receipt,
      size: _size(ref),
      style: _style(ref),
    );
  }

  /// حفظ الإيصال على الجهاز كملف PDF، وبيرجّع مساره عشان نقوله للمستخدم
  /// فين. على الويب مفيش ملفات محلية، فبيرجّع null.
  static Future<String?> save(WidgetRef ref, Receipt receipt) async {
    if (kIsWeb) return null;
    final Uint8List bytes = await PdfReceiptBuilder.build(
      receipt: receipt,
      size: _size(ref),
      style: _style(ref),
    );
    final Directory? dir =
        await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
    if (dir == null) return null;
    final String name = _fileName(receipt);
    final File file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static String _fileName(Receipt receipt) {
    final String suffix = receipt.invoiceNumber?.trim().isNotEmpty == true
        ? receipt.invoiceNumber!.trim()
        : receipt.saleId;
    return 'receipt-$suffix.pdf';
  }
}
