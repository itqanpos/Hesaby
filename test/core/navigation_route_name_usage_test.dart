import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// التنقّل بالاسم لازم يعدّي من `goNamed` / `pushNamed`.
///
/// `context.go(AppRouter.settingsName)` بيبعت الاسم لـgo_router كأنه مسار،
/// فمش بيطابق أي راوت: في الديبج بيطلع assertion، وفي الريليز الصفحة بتفضل
/// زي ما هي — الزر باين وشكله شغال وهو مش بيعمل حاجة. ده اللي كان بيحصل في
/// زر الرجوع في الإعدادات وصفحاتها الفرعية.
void main() {
  test('مفيش go/push باسم راوت بدل المسار', () {
    final RegExp pattern = RegExp(r'\.(go|push)\(\s*AppRouter\.\w+Name\b');
    final List<String> offenders = <String>[];

    for (final FileSystemEntity entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final List<String> lines = entity.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        if (pattern.hasMatch(lines[i])) {
          offenders.add('${entity.path}:${i + 1}');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'استعمل goNamed/pushNamed (أو المسار …Path) بدل تمرير اسم الراوت '
          'لمكان بياخد مسار: ${offenders.join(', ')}',
    );
  });
}
