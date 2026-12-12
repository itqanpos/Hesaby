// lib/core/printing/pdf_handoff.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:printing/printing.dart';

/// Hands a finished PDF to the user.
///
/// On the web `Printing.sharePdf` builds a blob link and clicks it. That click
/// happens after the PDF has been built (an await), so the browser sees no user
/// gesture: Chrome opens a blank tab instead of the file. Every print path went
/// through it, so printing on the web was dead in all of them.
///
/// The web therefore prints through [Printing.layoutPdf], which renders the PDF
/// into a hidden iframe and calls print() there: no new tab, no gesture needed.
/// Everywhere else the share sheet stays, because that is what hands the file
/// to WhatsApp or to a printer app on Android.
Future<void> handOffPdf({
  required Uint8List bytes,
  required String filename,
}) async {
  if (kIsWeb) {
    await Printing.layoutPdf(onLayout: (PdfPageFormat _) => bytes, name: filename);
    return;
  }
  await Printing.sharePdf(bytes: bytes, filename: filename);
}
