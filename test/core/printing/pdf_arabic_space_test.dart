// المسافة بين كلمتين عربيتين بتضيع في PDF لما النص فيه رقم — الحل في norm:
// مسافتين مكان مسافة، والزيادة هي اللي بتضيع.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/printing/pdf_shared_components.dart';

void main() {
  test('النص اللي فيه رقم بيطلع بمسافتين مكان كل مسافة', () {
    expect(
      PdfSharedFormat.norm('عصير مانجو 1 لتر'),
      'عصير  مانجو  1  لتر',
    );
  });

  test('النص من غير أرقام زي ما هو', () {
    expect(PdfSharedFormat.norm('جبنة بيضاء كجم'), 'جبنة بيضاء كجم');
  });

  test('الأرقام العربية بتتحول وتتضاعف مسافاتها', () {
    expect(PdfSharedFormat.norm('أرز مصري ٥ كجم'), 'أرز  مصري  5  كجم');
  });
}
