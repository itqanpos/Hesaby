// حوار إلغاء فاتورة الشراء كان ليه نصين: من القايمة «إرجاع كمياتها إلى
// المخزون» ومن صفحة الفاتورة «عكس كميات المخزون». الاختبار بيثبت إن الاتنين
// بقوا نفس النص، وإن النص بيمنشن إرجاع الكميات.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/purchases/presentation/purchase_cancel_message.dart';

void main() {
  test('إلغاء فاتورة مؤكدة بيذكر إرجاع الكميات للمخزون', () {
    final String message = purchaseCancelMessage(confirmed: true);
    expect(message, contains('إرجاع كمياتها إلى المخزون'));
    expect(message, isNot(contains('عكس كميات المخزون')));
    expect(message, contains('قد يفشل الإلغاء إذا استُهلكت الكميات'));
  });

  test('إلغاء مسودة مابيوعدش بإرجاع كميات', () {
    final String message = purchaseCancelMessage(confirmed: false);
    expect(message, contains('المسودة'));
    expect(message, isNot(contains('المخزون')));
  });

  test('الاتنين نفس النص بالحرف', () {
    expect(
      purchaseCancelMessage(confirmed: true),
      'سيتم إلغاء الفاتورة وإرجاع كمياتها إلى المخزون. '
      'قد يفشل الإلغاء إذا استُهلكت الكميات.',
    );
  });
}
