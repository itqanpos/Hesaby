// lib/core/printing/pdf_download_stub.dart
//
// Not the web: there is a real share sheet, so nothing to download here.

import 'dart:typed_data';

void downloadPdfBytes(Uint8List bytes, String filename) {
  throw UnsupportedError('downloadPdfBytes is web only');
}
