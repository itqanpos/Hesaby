// رندر شاشة «العهدة» على الويندوز — للفحص البصري فقط.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/custody/domain/entities/custody_dashboard.dart';
import 'package:hesabi/features/custody/presentation/pages/custody_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/shared/layouts/app_shell.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeReps extends CustodyRepsNotifier {
  @override
  Future<List<CustodyRepSummary>> build() async => const <CustodyRepSummary>[
        CustodyRepSummary(
          salesRepId: 'r1',
          userId: 'u1',
          fullName: 'محمد عبد الله',
          repType: 'custody',
          isProvisioned: true,
          cashBalance: 2380,
          totalStockQty: 18,
          distinctProducts: 3,
        ),
        CustodyRepSummary(
          salesRepId: 'r2',
          userId: 'u2',
          fullName: 'أحمد سمير',
          repType: 'custody',
          isProvisioned: true,
          cashBalance: 0,
          totalStockQty: 42,
          distinctProducts: 6,
        ),
        CustodyRepSummary(
          salesRepId: 'r3',
          userId: 'u3',
          fullName: 'سيد إبراهيم',
          repType: 'custody',
          isProvisioned: true,
          cashBalance: 990,
          totalStockQty: 7,
          distinctProducts: 2,
        ),
      ];
}

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview custody desktop', (tester) async {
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
          custodyRepsProvider.overrideWith(_FakeReps.new),
          mainTreasuryBalanceProvider.overrideWith((Ref ref) async => 48250.0),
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
          home: const AppShell(
            hideAppBar: true,
            constrainContentWidth: false,
            applyHorizontalPadding: false,
            body: CustodyPage(),
          ),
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
      await File('/downloads/custody-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
