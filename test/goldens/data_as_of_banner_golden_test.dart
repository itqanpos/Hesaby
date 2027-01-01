// test/goldens/data_as_of_banner_golden_test.dart
//
// سطر «بيانات آخر تحديث» فوق شاشة الخزنة — الشكل على ٣٩٠ عشان نتأكد إنه
// سطر واحد ما بيكسرش ولا بيتقص.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/cash/presentation/widgets/data_as_of_banner.dart';

import 'golden_harness.dart';

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('سطر آخر تحديث — ٣٩٠', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: AppColors.surface,
            body: Padding(
              padding: const EdgeInsets.all(AppSpacing.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  DataAsOfBanner(
                    asOf: DateTime(2027, 1, 1, 21, 15),
                    now: DateTime(2027, 1, 1, 23, 0),
                  ),
                  const Expanded(
                    child: ColoredBox(color: AppColors.surfaceMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/data_as_of_banner_390.png'),
    );
  });
}
