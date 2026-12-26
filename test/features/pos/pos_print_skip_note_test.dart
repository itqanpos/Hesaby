// سطر «ليه الإيصال ماتطبعش» على كارت ما بعد البيع.
//
// المطلوب: سطر واحد بس، بيفرّق بين «الطباعة المباشرة مقفولة في الإعدادات» و
// «مفيش طابعة مربوطة»، وبيقول البديل (تنزيل/مشاركة) في نفس السطر. الطباعة
// اللي نجحت مالهاش سطر، واللي ماطلبش طباعة أصلًا مابيتقالهوش حاجة.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/dialogs/pos_sale_success_card.dart';

void main() {
  test('ماطلبش طباعة → مفيش سطر خالص', () {
    expect(posPrintSkipNote(null), isNull);
  });

  test('الطباعة المباشرة مقفولة في الإعدادات → السبب والبديل', () {
    final String note = posPrintSkipNote(PosPrintSkipReason.directPrintOff)!;
    expect(note, contains('الإعدادات'));
    expect(note, contains('تنزّله أو تشاركه'));
  });

  test('مفيش طابعة مربوطة → السبب والبديل', () {
    final String note = posPrintSkipNote(PosPrintSkipReason.noPrinter)!;
    expect(note, contains('طابعة'));
    expect(note, contains('تنزّله أو تشاركه'));
  });

  test('الحالتين مختلفتين فعلًا — مش نفس النص', () {
    expect(
      posPrintSkipNote(PosPrintSkipReason.directPrintOff),
      isNot(posPrintSkipNote(PosPrintSkipReason.noPrinter)),
    );
  });
}
