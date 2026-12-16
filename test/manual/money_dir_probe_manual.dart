import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:hesabi/core/printing/pdf_shared_components.dart';

void main() {
  test('money direction variants', () async {
    final pw.ThemeData theme = await PdfSharedFonts.loadTheme();
    final doc = pw.Document(theme: theme);
    final String m = PdfSharedFormat.money(19060);
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat(80 * PdfPageFormat.mm, 90 * PdfPageFormat.mm),
      margin: const pw.EdgeInsets.all(6),
      textDirection: pw.TextDirection.rtl,
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pw.Text('A plain', style: const pw.TextStyle(fontSize: 7)),
          pw.Text(PdfSharedFormat.norm(m),
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(fontSize: 9)),
          pw.Text('B ltr', style: const pw.TextStyle(fontSize: 7)),
          pw.Text(PdfSharedFormat.norm(m),
              textAlign: pw.TextAlign.right,
              textDirection: pw.TextDirection.ltr,
              style: pw.TextStyle(fontSize: 9)),
          pw.Text('C ltr+left', style: const pw.TextStyle(fontSize: 7)),
          pw.Text(PdfSharedFormat.norm(m),
              textAlign: pw.TextAlign.left,
              textDirection: pw.TextDirection.ltr,
              style: pw.TextStyle(fontSize: 9)),
          pw.Text('D plain left', style: const pw.TextStyle(fontSize: 7)),
          pw.Text(PdfSharedFormat.norm(m),
              textAlign: pw.TextAlign.left,
              style: pw.TextStyle(fontSize: 9)),
        ],
      ),
    ));
    final Uint8List bytes = await doc.save();
    await File('/downloads/money-dir-probe.pdf').writeAsBytes(bytes);
    expect(bytes.length, greaterThan(500));
  });
}
