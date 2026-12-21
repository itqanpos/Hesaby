// test/shared/device_limit_gate_test.dart
//
// حد أجهزة الباقة: الحجب لازم يمنع المحتوى، ويسمح بالخروج من غير قفل التطبيق.
//
// السكرين شوت بيتولّد بأمر يدوي ومش بيتقارن في CI:
//   DEVICE_GATE_GOLDEN=1 flutter test test/shared/device_limit_gate_test.dart --update-goldens

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/company_device.dart';
import 'package:hesabi/features/companies/presentation/providers/company_devices_providers.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/widgets/device_limit_gate.dart';

final bool _golden = Platform.environment['DEVICE_GATE_GOLDEN'] == '1';

DeviceRegistrationResult _rejected() => const DeviceRegistrationResult(
      allowed: false,
      usage: 9,
      limit: 8,
      message: 'وصلت للحد الأقصى للأجهزة في باقتك (8 أجهزة). '
          'احذف جهاز قديم من «إدارة الأجهزة» وحاول تاني.',
    );

ThemeData _theme() => AppTheme.light().copyWith(
      textTheme: AppTheme.light().textTheme.apply(fontFamily: 'Cairo'),
    );

void main() {
  setUpAll(() async {
    final FontLoader loader = FontLoader('Cairo');
    for (final String path in <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ]) {
      final ByteData data = await rootBundle.load(path);
      loader.addFont(Future<ByteData>.value(data));
    }
    await loader.load();

    // خط أيقونات Material من SDK نفسه — من غيره الأيقونات بتطلع مربعات.
    final String? root = Platform.environment['FLUTTER_ROOT'];
    final File iconFont = File(
      '${root ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (iconFont.existsSync()) {
      final FontLoader icons = FontLoader('MaterialIcons');
      icons.addFont(Future<ByteData>.value(
          ByteData.view(iconFont.readAsBytesSync().buffer)));
      await icons.load();
    }
  });

  testWidgets('شاشة الحجب: رسالة السيرفر + مخرجين + مفيش تجاهل',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          deviceRegistrationProvider.overrideWith(
            (Ref ref) async => _rejected(),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _theme(),
          locale: const Locale('ar', 'EG'),
          home: const DeviceLimitGate(result: DeviceRegistrationResult(
            allowed: false,
            usage: 9,
            limit: 8,
            message: 'وصلت للحد الأقصى للأجهزة في باقتك (8 أجهزة). '
                'احذف جهاز قديم من «إدارة الأجهزة» وحاول تاني.',
          )),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مش هينفع تكمل من الجهاز ده'), findsOneWidget);
    expect(find.textContaining('8 أجهزة'), findsOneWidget);
    expect(find.text('إدارة الأجهزة'), findsOneWidget);
    expect(find.text('حاول تاني'), findsOneWidget);
    // مفيش أي طريق للدخول من غير ما يتفضّى مكان.
    expect(find.text('تجاهل'), findsNothing);
    expect(find.text('دخول على أي حال'), findsNothing);
    // والمستخدم اللي مش قادر يشيل جهاز ليه سطر واضح.
    expect(find.textContaining('كلّم مدير الشركة'), findsOneWidget);

    if (_golden) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/device_limit_gate_390.png'),
      );
    }
  });
}
