// Manual render harness — NOT named *_test.dart.
//
// يرندر القايمة الجانبية وإحنا واقفين على /reports، ويتأكد إن «التقارير»
// هو العنصر المتعلّم مش «لوحة التحكم».

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/layouts/app_shell.dart';

Future<void> _loadFonts() async {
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
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

Widget _page(String label) => AppShell(
      body: Center(child: Text(label)),
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('القايمة متعلّمة على التقارير مش لوحة التحكم', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
        onListen: (Object? args, MockStreamHandlerEventSink sink) {},
      ),
    );
    tester.view.physicalSize = const Size(780, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final GlobalKey key = GlobalKey();
    final GoRouter router = GoRouter(
      initialLocation: '/reports',
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) =>
              _page('لوحة التحكم'),
        ),
        GoRoute(
          path: '/reports',
          builder: (BuildContext context, GoRouterState state) =>
              _page('التقارير'),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: router,
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light().copyWith(
            textTheme: AppTheme.light().textTheme.apply(fontFamily: 'Cairo'),
          ),
          builder: (BuildContext context, Widget? child) => RepaintBoundary(
            key: key,
            child: child,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // فتح القايمة برمجيًا (زرار ☰ مالوش semantics label هنا).
    final ScaffoldState scaffold =
        tester.state<ScaffoldState>(find.byType(Scaffold).first);
    scaffold.openDrawer();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // ignore: avoid_print
    print('DRAWER OPEN, tiles='
        '${find.text('التقارير').evaluate().length}');

    // الضغط على «التقارير» من القايمة — ده اللي محمد بيقول إنه مش بيدخّل.
    final Finder reportsTile = find.text('التقارير').first;
    await tester.tap(reportsTile, warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    final Object? navErr = tester.takeException();
    if (navErr != null) {
      // ignore: avoid_print
      print('NAV EXCEPTION: $navErr');
    }
    // ignore: avoid_print
    print('AFTER TAP: page='
        '${find.text('التقارير').evaluate().length} '
        'dashboard=${find.text('لوحة التحكم').evaluate().length}');

    final Object? err = tester.takeException();
    if (err != null) {
      // ignore: avoid_print
      print('RENDER ISSUE: $err');
    }

    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/drawer-reports-390.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
