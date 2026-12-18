// lib/core/printing/pdf_handoff.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../utils/logger.dart';
import 'pdf_download_stub.dart'
    if (dart.library.html) 'pdf_download_web.dart' as downloader;

/// Hands a finished PDF to the user.
///
/// **Web is download only.** Every way of printing from the page ended the same
/// way in the browser the shop actually uses: a blank `about:blank` tab with an
/// empty document, no print dialog, and nothing thrown for us to catch.
/// `Printing.sharePdf` clicks a blob link (Chrome opens a tab for the PDF
/// viewer), `Printing.layoutPdf` prints from a hidden iframe, and printing from
/// an iframe we created ourselves did the same. The tab is opened by the
/// browser, not by our JavaScript, so there is no error to catch and no
/// fallback message that could show.
///
/// A download never opens a tab and never needs a PDF viewer, so on the web the
/// user gets the file and prints it from their own device. Everywhere else the
/// share sheet stays as it was.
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
}) async {
  if (!kIsWeb) {
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return;
  }

  if (context == null || !context.mounted) {
    // No context to show the window with: a download still works and never
    // opens a blank tab.
    if (downloader.downloadPdfBytes(bytes, filename)) return;
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return;
  }

  // الديالوج مايتقفلش غير لما التنزيل يرجّع نتيجة. قبل كده كان بيقفل على
  // طول، فلو التنزيل مابدأش المستخدم كان بيشوف الديالوج بيختفي ومفيش ملف —
  // ولا رسالة ولا تفسير.
  bool blocked = false;
  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => StatefulBuilder(
      builder: (BuildContext dialogContext, StateSetter setDialogState) {
        return AlertDialog(
      title: const Text('الملف جاهز'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(filename, style: Theme.of(dialogContext).textTheme.bodyMedium),
          const SizedBox(height: 8),
          Text(
            // نوع الملف بيحدد النص: «نزّل الفاتورة» على تقرير كانت غلط.
            'نزّل ${kind.noun} وافتحه من جهازك. '
            'الطباعة المباشرة من المتصفح مش متاحة.',
            style: Theme.of(dialogContext).textTheme.bodySmall,
          ),
          if (blocked) ...<Widget>[
            const SizedBox(height: 10),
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
        FilledButton(
          onPressed: () {
            // التنزيل ممكن مايبدأش من غير ما يرمي حاجة: بناء من غير
            // `dart:html`، أو متصفح بيمنع التنزيل. النتيجة بتتقال للمستخدم
            // جوه الديالوج نفسه — مش بسكوت.
            final bool started = downloader.downloadPdfBytes(bytes, filename);
            if (started) {
              Navigator.of(dialogContext).pop();
              return;
            }
            setDialogState(() => blocked = true);
          },
          child: const Text('تنزيل PDF'),
        ),
      ],
        );
      },
    ),
  );
}
