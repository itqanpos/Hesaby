// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// معاينة «آخر زيارة لكل مندوب» فوق الخريطة على 390.
// الخريطة نفسها مستبدلة بمستطيل رمادي — المطلوب اعتماد الشريط اللي فوقها.
//
//   flutter test --no-pub --update-goldens \
//     test/manual/reps_last_visit_preview_manual.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/pages/reps_map_page.dart';

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();
  final File icons = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/'
    'MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

final List<RepLastVisit> _rows = <RepLastVisit>[
  RepLastVisit(
    repId: 'r1',
    repName: 'أحمد سامي',
    customerName: 'كابيه النخيل',
    at: DateTime(2026, 12, 24, 11, 20),
    latitude: 31.04,
    longitude: 31.38,
  ),
  RepLastVisit(
    repId: 'r2',
    repName: 'محمود عبد الله',
    customerName: 'مكتبة الأمل',
    at: DateTime(2026, 12, 24, 10, 5),
    latitude: 31.05,
    longitude: 31.39,
  ),
  RepLastVisit(
    repId: 'r3',
    repName: 'طارق حسن',
    customerName: 'سوبر ماركت النور',
    at: DateTime(2026, 12, 23, 17, 40),
    latitude: 31.06,
    longitude: 31.4,
  ),
];

/// الشريط الحقيقي من الصفحة (`RepsLastVisitsStrip`) بيتغذى من provider،
/// فهنا بنحاكي نفس الشكل بنفس الودجت عن طريق نسخة معاينة.
class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('مواقع الزيارات')),
        body: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.s12, AppSpacing.s12, AppSpacing.s12, AppSpacing.s4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'المندوب',
                        border: OutlineInputBorder(),
                      ),
                      child: Text('كل المناديب',
                          style: theme.textTheme.bodyMedium),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    flex: 4,
                    child: Text('اليوم · الأسبوع · الشهر',
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ),
                ],
              ),
            ),
            RepsLastVisitsStrip(
              rows: _rows,
              selectedRepId: null,
              onSelect: (String? _) {},
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(AppSpacing.s12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                ),
                child: Center(
                  child: Text('الخريطة',
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _app() => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: const ProviderScope(child: _Preview()),
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('reps last visit 390', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/reps_last_visit_390.png'),
    );
  });
}
