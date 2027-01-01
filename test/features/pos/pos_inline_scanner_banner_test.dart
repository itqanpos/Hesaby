// test/features/pos/pos_inline_scanner_banner_test.dart
//
// بانر الكاميرا جوه شاشة البيع: الشكل الأساسي (هيدر + معاينة + خانة يدوية)
// وسلوك الإغلاق والإدخال اليدوي. المعاينة هنا بديل ساكن — الكاميرا الحقيقية
// مالهاش وجود في بيئة الاختبار.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_inline_barcode_scanner.dart';

void main() {
  Future<void> pumpBanner(
    WidgetTester tester, {
    required ValueChanged<String> onDetected,
    required VoidCallback onClose,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        debugShowCheckedModeBanner: false,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: PosInlineBarcodeScanner(
              height: 280,
              onDetected: onDetected,
              onClose: onClose,
              cameraPreview: const ColoredBox(color: Color(0xFF101413)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('البانر فيه الهيدر وخانة الباركود اليدوية', (
    WidgetTester tester,
  ) async {
    await pumpBanner(
      tester,
      onDetected: (_) {},
      onClose: () {},
    );

    expect(find.text('مسح الباركود'), findsOneWidget);
    expect(find.text('أدخل الباركود يدويًا'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byIcon(Icons.flash_off_outlined), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  testWidgets('X بيقفل البانر', (WidgetTester tester) async {
    int closed = 0;
    await pumpBanner(
      tester,
      onDetected: (_) {},
      onClose: () => closed++,
    );

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();

    expect(closed, 1);
  });

  testWidgets('الباركود اليدوي بيتبعت من غير مسافات وبيفضل في الخانة', (
    WidgetTester tester,
  ) async {
    final List<String> scanned = <String>[];
    await pumpBanner(
      tester,
      onDetected: scanned.add,
      onClose: () {},
    );

    await tester.enterText(find.byType(TextField), '6221031001234');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(scanned, <String>['6221031001234']);
    expect(find.text('6221031001234'), findsNothing);
  });

  testWidgets('الخانة الفاضية مابتضيفش حاجة', (WidgetTester tester) async {
    final List<String> scanned = <String>[];
    await pumpBanner(
      tester,
      onDetected: scanned.add,
      onClose: () {},
    );

    await tester.enterText(find.byType(TextField), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(scanned, isEmpty);
  });
}
