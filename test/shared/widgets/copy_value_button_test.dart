import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/shared/widgets/copy_value_button.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String? copied;

  setUp(() {
    copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform,
            (MethodCall call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pumpButton(WidgetTester tester, String? value) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: CopyValueButton(
              value: value,
              copiedMessage: 'اتنسخ رقم التليفون',
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('بينسخ الرقم لاتيني من غير مسافات ويوري تأكيد',
      (WidgetTester tester) async {
    await pumpButton(tester, '٠١٠٠ ٠٠٠-٠٠٠٠');
    expect(find.text('نسخ الرقم'), findsOneWidget);

    await tester.tap(find.text('نسخ الرقم'));
    await tester.pump();

    expect(copied, '01000000000');
    expect(find.text('اتنسخ رقم التليفون'), findsOneWidget);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('مش بيظهر لو الرقم فاضي أو null أو مسافات',
      (WidgetTester tester) async {
    for (final String? value in <String?>[null, '', '   ']) {
      await pumpButton(tester, value);
      expect(find.text('نسخ الرقم'), findsNothing,
          reason: 'اتظهر لرقم: «$value»');
    }

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('بينسخ علامة + للرقم الدولي', (WidgetTester tester) async {
    await pumpButton(tester, '+20 100 000 0000');
    await tester.tap(find.text('نسخ الرقم'));
    await tester.pump();
    expect(copied, '+201000000000');

    // نفس السبب: بانر الرسالة بيسيب مؤقت إخفاء 3 ثواني.
    await tester.pump(const Duration(seconds: 4));
  });
}
