import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hesabi/core/telemetry/telemetry.dart';

/// الشاشات في التطبيق مسجّلة بمسارات مش بأسماء، فالمراقب لازم يعرف الشاشة من
/// المسار نفسه — من غير ده مفيش `screen_open` ولا سياق للخطأ.
void main() {
  tearDown(Telemetry.debugReset);

  testWidgets('بيسجّل الشاشة من المسار ويتبع التنقّل', (WidgetTester tester) async {
    final TelemetryRouteObserver observer = TelemetryRouteObserver();
    final GoRouter router = GoRouter(
      initialLocation: '/first',
      observers: <NavigatorObserver>[observer],
      routes: <RouteBase>[
        GoRoute(
          path: '/first',
          builder: (_, __) => const Scaffold(body: Text('first')),
        ),
        GoRoute(
          path: '/second',
          builder: (_, __) => const Scaffold(body: Text('second')),
        ),
      ],
    );
    observer.attachRouter(router);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(Telemetry.screen, '/first');

    router.go('/second');
    await tester.pumpAndSettle();
    expect(Telemetry.screen, '/second');
  });
}
