// رندر عمود «الدفع» في جدول الفواتير على 1024.
// بيانات الجدول مصنوعة (—) ما عدا الشارات نفسها: المطلوب قياس العمود،
// مش محاكاة فاتورة حقيقية. الصور في goldens/ وبتتولد بـ--update-goldens.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/shared/desktop/desktop_kit.dart';

Future<void> _loadCairo() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String file in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final Uint8List bytes = File(file).readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Widget _table(double payWidth) {
  const List<String> labels = <String>['غير مدفوعة', 'مدفوعة', 'جزئية'];
  return Directionality(
    textDirection: TextDirection.rtl,
    child: MaterialApp(
      theme: ThemeData(fontFamily: 'Cairo'),
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.white,
        body: SizedBox(
          width: 1024,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const DesktopTableHeader(
                columns: <DesktopColumn>[
                  DesktopColumn('رقم الفاتورة', width: 100),
                  DesktopColumn('العميل', flex: 3),
                  DesktopColumn('البائع', width: 72),
                  DesktopColumn('التاريخ', width: 92),
                  DesktopColumn('الدفع', width: 100),
                  DesktopColumn('الإجمالي', width: 80, align: TextAlign.end),
                  DesktopColumn('صافي المستحق', width: 108, align: TextAlign.end),
                  DesktopColumn('الحالة', width: 104),
                ],
              ),
              for (final String label in labels)
                SizedBox(
                  height: 30,
                  child: Row(
                    children: <Widget>[
                      const DeskCell(Text('—'), width: 100),
                      const DeskCell(Text('—'), flex: 3),
                      const DeskCell(Text('—'), width: 72),
                      const DeskCell(Text('—'), width: 92),
                      DeskCell(
                        DeskBadge(
                          label: label,
                          foreground: const Color(0xFF1B5E20),
                          background: const Color(0xFFE8F5E9),
                        ),
                        width: payWidth,
                      ),
                      const DeskCell(Text('—'), width: 80, align: TextAlign.end),
                      const DeskCell(Text('—'), width: 108, align: TextAlign.end),
                      const DeskCell(Text('—'), width: 104),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadCairo);

  testWidgets('عمود الدفع قبل 84', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 160));
    await tester.pumpWidget(_table(84));
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/payment_badge_before_84.png'),
    );
  });

  testWidgets('عمود الدفع بعد 100', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 160));
    await tester.pumpWidget(_table(100));
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/payment_badge_after_100.png'),
    );
  });
}
