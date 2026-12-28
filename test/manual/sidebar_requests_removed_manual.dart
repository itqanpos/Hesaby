// إثبات شيل بند «طلبات توريد البضاعة» من السايد بار — للفحص البصري فقط.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/custody/domain/entities/custody_dashboard.dart';
import 'package:hesabi/features/custody/domain/entities/stock_request.dart';
import 'package:hesabi/features/custody/presentation/pages/custody_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() {
    final DateTime now = DateTime(2026, 12, 1);
    final Company company = Company(
      id: 'c1',
      name: 'سوبر ماركت الأمانة',
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    final Branch branch = Branch(
      id: 'b1',
      companyId: 'c1',
      name: 'الفرع الرئيسي',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    return CompanyContextState(
      status: CompanyContextStatus.ready,
      companies: <Company>[company],
      currentCompany: company,
      branches: <Branch>[branch],
      currentBranch: branch,
    );
  }
}

class _FakeOverview extends CustodyOverviewNotifier {
  @override
  Future<List<CustodyRepSummary>> build() async => <CustodyRepSummary>[
        CustodyRepSummary(
          salesRepId: 'r1',
          userId: 'u1',
          fullName: 'أحمد سيد إبراهيم عبد الرحمن',
          repType: 'custody',
          treasuryId: 't1',
          warehouseId: 'w1',
          isProvisioned: true,
          cashBalance: 640,
          totalStockQty: 80,
          distinctProducts: 4,
          stockValueCost: 4318,
          todaySales: 1240,
          todayCollections: 1240,
          shiftOpen: true,
          shiftOpenedAt: DateTime(2026, 12, 27, 9),
          cashLastMovement: DateTime(2026, 12, 27, 12, 10),
        ),
        CustodyRepSummary(
          salesRepId: 'r2',
          userId: 'u2',
          fullName: 'خالد مندوب',
          repType: 'custody',
          treasuryId: 't2',
          warehouseId: 'w2',
          isProvisioned: true,
          cashBalance: 315,
          totalStockQty: 124,
          distinctProducts: 9,
          stockValueCost: 2554,
          todaySales: 780,
          todayCollections: 700,
          shiftOpen: true,
          cashLastMovement: DateTime(2026, 12, 27, 11, 10),
        ),
      ];
}

const _teal = Color(0xff0f7b6c);

Future<void> _loadFonts() async {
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
}

List<Override> _overrides() => <Override>[
      authProvider.overrideWith(_PreviewAuth.new),
      networkStatusStreamProvider
          .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
      companyContextProvider.overrideWith(_FakeContext.new),
      custodyOverviewProvider.overrideWith(_FakeOverview.new),
      custodyTodayMovementsProvider
          .overrideWith((Ref ref) async => const <CustodyMovement>[]),
      allStockRequestsProvider.overrideWith((Ref ref) async => <StockRequest>[]),
      mainTreasuryBalanceProvider.overrideWith((Ref ref) async => 10929.05),
    ];

Widget _app() {
  final GoRouter router = GoRouter(
    initialLocation: '/custody',
    routes: <RouteBase>[
      GoRoute(
        path: '/custody',
        name: 'custody',
        builder: (BuildContext context, GoRouterState state) =>
            const CustodyPage(embedded: false),
      ),
      GoRoute(
        path: '/custody/requests',
        name: 'custody-requests',
        builder: (BuildContext context, GoRouterState state) => const Scaffold(
          body: Center(child: Text('صفحة طلبات توريد البضاعة')),
        ),
      ),
      GoRoute(
        path: '/employees',
        name: 'employees',
        builder: (BuildContext context, GoRouterState state) =>
            const Scaffold(body: Center(child: Text('الفريق'))),
      ),
    ],
  );
  return MaterialApp.router(
    routerConfig: router,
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
  );
}

Future<void> _save(GlobalKey key, String path) async {
  final RenderRepaintBoundary boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final ui.Image image = await boundary.toImage();
  final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  await File(path).writeAsBytes(bytes!.buffer.asUint8List());
  image.dispose();
}

Future<void> _pump(WidgetTester tester, Size size, GlobalKey key) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.runAsync(_loadFonts);
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ProviderScope(overrides: _overrides(), child: _app()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('السايدبار — ويندوز', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    await _pump(tester, const Size(1440, 900), key);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => _save(key, '/downloads/sidebar-no-requests-desktop.png'));
  });

  testWidgets('القايمة — موبايل', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    await _pump(tester, const Size(390, 844), key);
    final ScaffoldState scaffold =
        tester.state<ScaffoldState>(find.byType(Scaffold).first);
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => _save(key, '/downloads/sidebar-no-requests-mobile.png'));
  });

  testWidgets('زرار «طلب توريد» بيفتح الصفحة', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    await _pump(tester, const Size(390, 844), key);
    await tester.tap(find.text('طلب توريد').first);
    await tester.pumpAndSettle();
    expect(find.text('صفحة طلبات توريد البضاعة'), findsOneWidget);
    await tester.runAsync(() => _save(key, '/downloads/custody-request-button.png'));
  });
}
