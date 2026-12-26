import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/shared/desktop/desktop_kit.dart';

void main() {
  testWidgets('valueFirst بيحط الرقم على يمين الاسم في RTL',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: DesktopKpiStrip(
                items: <DeskKpi>[
                  DeskKpi('زيارة', '24', valueFirst: true),
                  DeskKpi('مندوب', '4'),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    // «24 زيارة»: الرقم يمين الاسم.
    expect(
      tester.getCenter(find.text('24')).dx,
      greaterThan(tester.getCenter(find.text('زيارة')).dx),
      reason: 'الرقم لازم يبقى على يمين الاسم لما valueFirst',
    );

    // الافتراضي ما اتغيّرش: الاسم يمين الرقم («مندوب 4»).
    expect(
      tester.getCenter(find.text('مندوب')).dx,
      greaterThan(tester.getCenter(find.text('4')).dx),
      reason: 'الافتراضي لازم يفضل الاسم الأول',
    );
  });
}
