// lib/core/printing/pdf_print_stub.dart
//
// غير الويب: الطباعة بتمر على Printing.layoutPdf في pdf_handoff.dart، فالدالة
// دي مش بتستخدم هناك.
import 'dart:typed_data';

Future<bool> printPdfInPage(Uint8List bytes, {String? filename}) async => false;
