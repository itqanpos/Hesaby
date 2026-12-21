// test/goldens/shift_debug_badge_golden_test.dart
//
// صورة للعدّاد التشخيصي المؤقت (`?shiftdebug=1`) — للتأكد إنه بيترسم
// وبيفرّق بين مسار `visibilitychange` ومسار `resumed`.
//
// **مؤقت زي العدّاد نفسه.**

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/shared/widgets/shift_refresh_debug.dart';
import 'package:hesabi/shared/widgets/shift_status_refresher.dart';

import 'golden_harness.dart';

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('عدّاد الوردية التشخيصي', (WidgetTester tester) async {
    ShiftRefreshDebug.forceEnabled = true;
    ShiftRefreshDebug.fixedNow = DateTime(2026, 12, 20, 22, 15, 37);
    ShiftRefreshDebug.instance.noteVisibility();
    ShiftRefreshDebug.instance.noteVisibility();
    ShiftRefreshDebug.instance.noteResumed();
    addTearDown(() {
      ShiftRefreshDebug.forceEnabled = false;
      ShiftRefreshDebug.fixedNow = null;
    });

    await pumpGolden(
      tester,
      const ShiftStatusRefresher(
        child: Scaffold(
          body: Center(child: Text('محتوى الشاشة')),
        ),
      ),
      overrides: <Override>[],
    );

    expect(find.textContaining('vis:2'), findsOneWidget);
    expect(find.textContaining('res:1'), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/shift_debug_badge_390.png'),
    );
  });
}
