// lib/core/input/digit_key_tracker.dart
//
// مستمع واحد على الكيبورد في جذر التطبيق بيسجّل أزرار الأرقام اللي الكاشير
// بيدوس عليها فعليًا — عشان خانة الأرقام تقدر تاخد الرقم حتى لو لوحة ويندوز
// العربية بعتت حرف أو رمز مكانه.
//
// المستمع مابيمنعش أي حاجة: بيرجّع `false` دايمًا، فكل الاختصارات والشاشات
// شغالة زي ما هي.

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'physical_digit_key.dart';

class DigitKeyTracker extends StatefulWidget {
  const DigitKeyTracker({super.key, required this.child});

  final Widget child;

  @override
  State<DigitKeyTracker> createState() => _DigitKeyTrackerState();
}

class _DigitKeyTrackerState extends State<DigitKeyTracker> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      final String? digit = PhysicalDigitKey.digitOf(event.physicalKey);
      if (digit != null) PhysicalDigitKey.record(digit);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
