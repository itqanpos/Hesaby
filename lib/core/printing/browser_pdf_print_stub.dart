// lib/core/printing/browser_pdf_print_stub.dart
//
// Not the web: there is a real share sheet, so nothing to print here.
//
// The two functions mirror `browser_pdf_print_web.dart` so the caller can be
// written once and compiled everywhere.

import 'dart:typed_data';

/// No browser, no browser print.
bool canPrintPdfInBrowser() => false;

/// No browser, no browser print.
Future<bool> printPdfInBrowser(Uint8List bytes) async => false;
