// lib/core/printing/pdf_handoff.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../app/theme/app_colors.dart';
import '../utils/logger.dart';
import 'browser_pdf_print_stub.dart'
    if (dart.library.html) 'browser_pdf_print_web.dart' as browser_print;
import 'pdf_download_stub.dart'
    if (dart.library.html) 'pdf_download_web.dart' as downloader;

/// Hands a finished PDF to the user.
///
/// **On the web the sheet is the PDF itself.** Printing the app page printed an
/// A4 screenshot of the canvas with the browser's own header and footer, so a
/// receipt never came out at 80 mm. Now a receipt is handed over as an 80 mm
/// PDF page: the browser either prints that document (desktop, where a PDF
/// renders inline) or the user downloads it and prints it from their device.
/// Printing the app page itself is never the receipt.
///
/// Everywhere else the share sheet stays as it was.
/// نوع الملف اللي بنسلّمه، عشان نص الديالوج يقول الحقيقة.
///
/// قبل كده كان مكتوب «نزّل الفاتورة» على طول — حتى وإنت بتصدّر تقرير أو
/// لوحة تحكم.
enum PdfHandoffKind {
  invoice('الفاتورة'),
  report('التقرير'),
  dashboard('ملف لوحة التحكم'),
  statement('كشف الحساب'),
  shiftReport('تقرير الوردية'),
  purchaseInvoice('فاتورة المشتريات'),
  returnReceipt('إيصال المرتجع'),
  other('الملف');

  const PdfHandoffKind(this.noun);

  /// الاسم اللي بيدخل في نص الديالوج: «الفاتورة» / «التقرير» ...
  final String noun;
}

Future<void> handOffPdf({
  required Uint8List bytes,
  required String filename,
  BuildContext? context,
  PdfHandoffKind kind = PdfHandoffKind.other,
  double? paperWidthMm,
}) async {
  if (!kIsWeb) {
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return;
  }

  // ورق رول (٨٠ مم): الورقة هي مستند الـPDF نفسه، فمقاسها مقاس الصفحة
  // والهوامش صفر ومفيش هيدر/فوتر من المتصفح. ده اللي بيتعرض في الديالوج.
  final bool receiptPaper = paperWidthMm != null;
  final bool canPrint = receiptPaper && browser_print.canPrintPdfInBrowser();

  if (context == null || !context.mounted) {
    // مفيش شاشة نعرض عليها الديالوج: التنزيل بيشتغل ومابيفتحش تاب فاضي.
    // مش بنطبع لوحدنا هنا — حوار طباعة بيطلع من غير ما حد يطلبه بيلخبط.
    if (downloader.downloadPdfBytes(bytes, filename)) return;
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return;
  }

  // الديالوج مايتقفلش غير لما التنزيل يرجّع نتيجة. قبل كده كان بيقفل على
  // طول، فلو التنزيل مابدأش المستخدم كان بيشوف الديالوج بيختفي ومفيش ملف —
  // ولا رسالة ولا تفسير.
  bool blocked = false;
  bool printFailed = false;
  bool printing = false;
  bool printStarted = false;
  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => StatefulBuilder(
      builder: (BuildContext dialogContext, StateSetter setDialogState) {
        void download() {
          // التنزيل ممكن مايبدأش من غير ما يرمي حاجة: بناء من غير
          // `dart:html`، أو متصفح بيمنع التنزيل. النتيجة بتتقال للمستخدم
          // جوه الديالوج نفسه — مش بسكوت.
          final bool started = downloader.downloadPdfBytes(bytes, filename);
          if (started) {
            Navigator.of(dialogContext).pop();
            return;
          }
          setDialogState(() => blocked = true);
        }

        return AlertDialog(
      title: Text(receiptPaper ? 'إيصال ٨٠ مم جاهز' : 'الملف جاهز'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(filename, style: Theme.of(dialogContext).textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.s8),
          Text(
            receiptPaper
                // ورق ٨٠ مم: بنقول المقاس صريح، لأن اللي بيطبع لازم يتأكد
                // إن الطابعة على ٨٠ مم مش A4.
                ? 'الورقة بعرض ٨٠ مم وبهوامش صفر، بنفس عناصر إيصال نقطة البيع '
                    'وبنفس الترتيب، ومن غير هيدر ولا فوتر من المتصفح.'
                // نوع الملف بيحدد النص: «نزّل الفاتورة» على تقرير كانت غلط.
                : 'نزّل ${kind.noun} وافتحه من جهازك. '
                    'الطباعة المباشرة من المتصفح مش متاحة.',
            style: Theme.of(dialogContext).textTheme.bodySmall,
          ),
          if (printStarted) ...<Widget>[
            const SizedBox(height: AppSpacing.s10),
            Text(
              'لو نافذة الطباعة ماظهرتش، نزّل الملف واطبعه من جهازك — '
              'نفس مقاس ٨٠ مم.',
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
          ],
          if (printFailed) ...<Widget>[
            const SizedBox(height: AppSpacing.s10),
            Text(
              'المتصفح مافتحش الطباعة. نزّل الملف واطبعه من جهازك — '
              'هيطلع بنفس مقاس ٨٠ مم.',
              style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: Theme.of(dialogContext).colorScheme.error,
                  ),
            ),
          ],
          if (blocked) ...<Widget>[
            const SizedBox(height: AppSpacing.s10),
            Text(
              'المتصفح منع تنزيل الملف. اسمح بالتنزيلات لهذا الموقع وحاول '
              'تاني، أو افتح الملف في تاب جديد.',
              style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: Theme.of(dialogContext).colorScheme.error,
                  ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('إلغاء'),
        ),
        if (blocked)
          TextButton(
            onPressed: () async {
              try {
                await Printing.sharePdf(bytes: bytes, filename: filename);
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              } on Object catch (error) {
                AppLogger.warning('PDF open-in-tab failed: $error');
              }
            },
            child: const Text('افتح الملف في تاب جديد'),
          ),
        if (canPrint)
          TextButton(
            onPressed: printing
                ? null
                : () async {
                    setDialogState(() {
                      printing = true;
                      printFailed = false;
                    });
                    final bool printed =
                        await browser_print.printPdfInBrowser(bytes);
                    if (!dialogContext.mounted) return;
                    setDialogState(() {
                      printing = false;
                      printFailed = !printed;
                      printStarted = printed;
                    });
                  },
            child: Text(printing ? 'جاري الطباعة…' : 'طباعة الآن'),
          ),
        if (canPrint)
          TextButton(
            onPressed: download,
            child: const Text('تنزيل PDF'),
          )
        else
          FilledButton(
            onPressed: download,
            child: const Text('تنزيل PDF'),
          ),
      ],
        );
      },
    ),
  );
}
