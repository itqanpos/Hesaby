import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// محمد: «تمام بس طبق الونا» — الشاشة كانت بكارت أخضر مكتوب بالإيد على الموبايل
/// وبألوان الثيم على الديسكتوب، فنفس الكارت كان بلونين.
void main() {
  test('شاشة الورديات مفيهاش لون مكتوب بالإيد', () {
    final String source = File(
      'lib/features/cash/presentation/pages/shifts_page.dart',
    ).readAsStringSync();

    expect(
      RegExp(r'Color\(0x').allMatches(source).length,
      0,
      reason: 'أي لون في الشاشة لازم ييجي من Theme.of(context) أو من التوكنز',
    );
    expect(source.contains('Colors.white'), isFalse);
    expect(source.contains('Colors.black'), isFalse);
  });
}
