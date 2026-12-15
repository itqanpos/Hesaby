// رندر شاشة «الإشعارات» على الويندوز — للفحص البصري فقط.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/notifications/data/models/company_notification.dart';
import 'package:hesabi/features/notifications/presentation/pages/notifications_page.dart';
import 'package:hesabi/features/notifications/presentation/providers/notifications_providers.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeNotifications extends NotificationsNotifier {
  @override
  Future<List<CompanyNotification>> build() async => <CompanyNotification>[
        CompanyNotification(
          id: 'n1',
          companyId: 'co1',
          type: 'low_stock',
          severity: NotificationSeverity.warning,
          title: 'المخزون منخفض',
          body: 'أرز مصري 1 كجم وصل للحد الأدنى (3 وحدات).',
          route: null,
          entityId: null,
          createdAt: DateTime(2026, 12, 15, 9, 30),
          isRead: false,
        ),
        CompanyNotification(
          id: 'n2',
          companyId: 'co1',
          type: 'subscription',
          severity: NotificationSeverity.info,
          title: 'الاشتراك بيخلص قريب',
          body: 'باقي 12 يوم على انتهاء الاشتراك.',
          route: null,
          entityId: null,
          createdAt: DateTime(2026, 12, 14, 18, 5),
          isRead: true,
        ),
      ];
}

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview notifications desktop (windows platform)', (tester) async {
    // Runs the same screen with the platform Windows reports, so the
    // push card's Windows branch is the one exercised.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader('Cairo')
            ..addFont(File('assets/fonts/Cairo-Regular.ttf')
                .readAsBytes()
                .then(ByteData.sublistView))
            ..addFont(File('assets/fonts/Cairo-Bold.ttf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
    });
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: <Override>[
          authProvider.overrideWith(_PreviewAuth.new),
          networkStatusStreamProvider
              .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          notificationsProvider.overrideWith(_FakeNotifications.new),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Cairo',
            colorScheme: ColorScheme.fromSeed(seedColor: _teal)
                .copyWith(surface: Colors.white),
            scaffoldBackgroundColor: const Color(0xfff5f7f7),
          ),
          home: const NotificationsPage(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/notifications-desktop-windows.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
