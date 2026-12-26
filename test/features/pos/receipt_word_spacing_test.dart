import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:hesabi/core/printing/pdf_shared_components.dart';

/// المسافة بين كلمتين في الإيصال المطبوع.
///
/// خط Cairo مسافته 0.22em، وعلى مقاس الإيصال (7–9pt) دي بتطلع أقل من
/// 0.3mm بياض، فالكلمتين بيتقروا كلمة واحدة («أرز بلدي» → «أرزبلدي»).
/// الاختبار ده بيقرأ الـPDF نفسه: بيقيس المسافة بين كلمة والتانية من
/// إحداثيات الرسم، ويتأكد إن [PdfSharedFonts.wordSpacing] بيوسّعها فعلًا.
void main() {
  const double fontSize = 30;
  const String sample = 'أرز بلدي';

  /// أول إحداثيات x لكل كلمة في أول سطر من الـcontent stream.
  Future<List<double>> _wordOffsets(double wordSpacing) async {
    final pw.Font font = pw.Font.ttf(
      ByteData.sublistView(
          File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync()),
    );
    final pw.Document doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        textDirection: pw.TextDirection.rtl,
        build: (pw.Context ctx) => pw.Text(
          sample,
          style: pw.TextStyle(
              font: font, fontSize: fontSize, wordSpacing: wordSpacing),
        ),
      ),
    );
    final List<int> bytes = await doc.save();

    final RegExp streamRe = RegExp(r'stream\r?\n([\s\S]*?)endstream');
    for (final RegExpMatch m in streamRe.allMatches(latin1.decode(bytes))) {
      String text;
      try {
        text = latin1.decode(ZLibDecoder().convert(latin1.encode(m.group(1)!)));
      } catch (_) {
        continue;
      }
      if (!text.contains('TJ')) {
        continue;
      }
      return RegExp(r'([\d.]+) [\d.]+ Td')
          .allMatches(text)
          .map((RegExpMatch t) => double.parse(t.group(1)!))
          .toList();
    }
    fail('مفيش content stream فيه نص');
  }

  test('wordSpacing بيوسّع المسافة بين الكلمتين فعلًا في الـPDF', () async {
    final List<double> tight = await _wordOffsets(1);
    final List<double> wide = await _wordOffsets(PdfSharedFonts.wordSpacing);

    expect(tight.length, 2, reason: 'الكلمتين لازم يترسموا كـrunين منفصلين');
    expect(wide.length, 2);

    final double tightGap = tight.first - tight.last;
    final double wideGap = wide.first - wide.last;
    final double spaceEm = 0.22; // مسافة Cairo من hmtx (220/1000)
    final double extra = (PdfSharedFonts.wordSpacing - 1) * spaceEm * fontSize;

    expect(wideGap - tightGap, closeTo(extra, 0.05),
        reason: 'الزيادة لازم تساوي (wordSpacing-1) × مسافة الخط');
    expect(wideGap, greaterThan(0.30 * fontSize),
        reason: 'أقل من 0.30em بيطلع ملزوق على الورق');
  });

  test('الأسماء الملزوقة تفضل كلمتين بعد norm', () {
    const List<String> names = <String>[
      'أرز بلدي',
      'سكر بلدي',
      'مصر بلدي',
      'خبز بلدي',
      'شاي بلدي',
      'سكر ناعم',
    ];
    for (final String name in names) {
      final List<String> words = PdfSharedFormat.norm(name)
          .split(' ')
          .where((String w) => w.isNotEmpty)
          .toList();
      expect(words.length, 2, reason: '«$name» لازم تفضل كلمتين');
    }
  });
}
