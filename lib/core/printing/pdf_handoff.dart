// lib/core/printing/pdf_handoff.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'pdf_download_stub.dart'
    if (dart.library.html) 'pdf_download_web.dart' as downloader;
import 'pdf_print_stub.dart'
    if (dart.library.html) 'pdf_print_web.dart' as printer;

/// Hands a finished PDF to the user.
///
/// On the web the browser has to see a real click: `Printing.sharePdf` builds a
/// blob link and clicks it after the PDF is built, so Chrome opens a blank tab
/// instead of the file, and `Printing.layoutPdf` falls back to that same blob
/// link when the hidden iframe refuses to print. Both left the web with no
/// working print.
///
/// So on the web the user gets a small window with the file name and two
/// buttons: «طباعة», which prints from their own click, and «تنزيل», which is a
/// plain download. Everywhere else the share sheet stays as it was.
Future<void> handOffPdf({
  required Uint8List bytes,
  required String filename,
  BuildContext? context,
}) async {
  if (!kIsWeb) {
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return;
  }

  if (context == null || !context.mounted) {
    // No context to show the window with: a download still works and never
    // opens a blank tab.
    downloader.downloadPdfBytes(bytes, filename);
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('الملف جاهز'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(filename, style: Theme.of(dialogContext).textTheme.bodyMedium),
          const SizedBox(height: 8),
          Text(
            'اطبع الملف أو نزّله على الجهاز.',
            style: Theme.of(dialogContext).textTheme.bodySmall,
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () {
            downloader.downloadPdfBytes(bytes, filename);
            Navigator.of(dialogContext).pop();
          },
          child: const Text('تنزيل'),
        ),
        FilledButton(
          onPressed: () async {
            final ScaffoldMessengerState messenger =
                ScaffoldMessenger.of(context);
            Navigator.of(dialogContext).pop();
            // From our own click, into an iframe we own: no tab, and no
            // User-Agent guessing about whether this is a desktop browser.
            final bool printed = await printer.printPdfInPage(
              bytes,
              filename: filename,
            );
            if (!printed) {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text(
                    'المتصفح ده مش بيفتح نافذة الطباعة. استخدم «تنزيل» واطبع الملف من جهازك.',
                  ),
                ),
              );
            }
          },
          child: const Text('طباعة'),
        ),
      ],
    ),
  );
}
