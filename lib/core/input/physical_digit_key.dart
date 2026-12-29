// lib/core/input/physical_digit_key.dart
//
// الكاشير بيدوس على زرار «1» في الكيبورد، واللي بيوصل للتطبيق ممكن يبقى حاجة
// تانية خالص لو لوحة ويندوز عربي: «١» أو حرف عربي أو رمز، حسب اللوحة اللي
// متسطبة. الرقم اللي المستخدم قصده بيتحدد من الزرار نفسه (physical key) مش من
// الحرف اللي اللوحة بعتته.
//
// الملف ده بيسجّل آخر زرار رقم اتضغط، وخانة الأرقام بتاخد الرقم من هنا لما
// الحرف اللي وصل مش رقم.

import 'package:flutter/services.dart';

abstract final class PhysicalDigitKey {
  /// آخر زرار رقم اتضغط، والوقت اللي اتضغط فيه.
  static String? _digit;
  static int _pressedAtMs = 0;

  /// قد إيه الزرار يفضل «طازة» بعد الضغط. الحرف بيوصل من نص الويندوز بعد
  /// الضغط بشوية، فأي حاجة أقل من كده كانت هتضيّع الرقم.
  static const int freshMs = 700;

  /// أرقام الصف العلوي (1..0) وأرقام اللوحة الرقمية على اليمين.
  ///
  /// المفاتيح بـUSB HID usage، وهي ثابتة مهما كانت لغة الكيبورد.
  static const Map<int, String> _digitByHidUsage = <int, String>{
    0x0007001e: '1',
    0x0007001f: '2',
    0x00070020: '3',
    0x00070021: '4',
    0x00070022: '5',
    0x00070023: '6',
    0x00070024: '7',
    0x00070025: '8',
    0x00070026: '9',
    0x00070027: '0',
    0x00070059: '1',
    0x0007005a: '2',
    0x0007005b: '3',
    0x0007005c: '4',
    0x0007005d: '5',
    0x0007005e: '6',
    0x0007005f: '7',
    0x00070060: '8',
    0x00070061: '9',
    0x00070062: '0',
  };

  /// الرقم اللي الزرار ده بيدّيه، أو `null` لو مش زرار رقم.
  static String? digitOf(PhysicalKeyboardKey key) =>
      _digitByHidUsage[key.usbHidUsage];

  /// بيتنادى من مستمع الكيبورد في جذر التطبيق.
  static void record(String digit) {
    _digit = digit;
    _pressedAtMs = DateTime.now().millisecondsSinceEpoch;
  }

  /// آخر زرار رقم لو لسه طازة، ويتمسح بعد القراءة عشان ما يتكررش على حرف
  /// تاني جاي من لوحة تانية.
  static String? take() {
    final String? digit = _digit;
    if (digit == null) return null;
    _digit = null;
    if (DateTime.now().millisecondsSinceEpoch - _pressedAtMs > freshMs) {
      return null;
    }
    return digit;
  }

  /// بينضّف الحالة — الاختبارات بتستخدمه.
  static void reset() {
    _digit = null;
    _pressedAtMs = 0;
  }
}
