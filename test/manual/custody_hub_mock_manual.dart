// رندر شاشة «العهدة والمندوبين» على الموبايل والويندوز — للفحص البصري فقط.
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
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/custody/domain/entities/custody_dashboard.dart';
import 'package:hesabi/features/custody/domain/entities/custody_ledger_entry.dart';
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
          shiftOpenedAt: DateTime(2026, 12, 27, 9, 30),
          cashLastMovement: DateTime(2026, 12, 27, 11, 10),
        ),
        CustodyRepSummary(
          salesRepId: 'r3',
          userId: 'u3',
          fullName: 'ماجي',
          repType: 'custody',
          treasuryId: 't3',
          warehouseId: 'w3',
          isProvisioned: true,
          cashBalance: 0,
          totalStockQty: 76,
          distinctProducts: 6,
          stockValueCost: 2442.5,
          shiftOpen: false,
          cashLastMovement: DateTime(2026, 12, 26, 21, 15),
        ),
        CustodyRepSummary(
          salesRepId: 'r4',
          userId: 'u4',
          fullName: 'سيد كمال',
          repType: 'custody',
          isProvisioned: false,
          cashBalance: 0,
          totalStockQty: 0,
          distinctProducts: 0,
          stockValueCost: 0,
          shiftOpen: false,
        ),
      ];
}

List<CustodyMovement> _fakeMovements() => <CustodyMovement>[
        CustodyMovement(
          repName: 'أحمد سيد إبراهيم عبد الرحمن',
          entry: CustodyLedgerEntry(
            id: 'm1',
            transactionDate: DateTime(2026, 12, 27, 12, 10),
            direction: 'in',
            amount: 340,
            sourceType: 'custody_transfer_in',
            notes: 'من الخزنة الرئيسية',
          ),
        ),
        CustodyMovement(
          repName: 'خالد مندوب',
          entry: CustodyLedgerEntry(
            id: 'm2',
            transactionDate: DateTime(2026, 12, 27, 10, 15),
            direction: 'in',
            amount: 800,
            sourceType: 'custody_transfer_in',
            notes: 'من الخزنة الرئيسية',
          ),
        ),
        CustodyMovement(
          repName: 'ماجي',
          entry: CustodyLedgerEntry(
            id: 'm3',
            transactionDate: DateTime(2026, 12, 26, 21, 15),
            direction: 'out',
            amount: 2442.5,
            sourceType: 'custody_transfer_out',
            notes: 'إقفال وردية',
          ),
        ),
      ];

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

Future<void> _shoot(WidgetTester tester, Size size, String path) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.runAsync(_loadFonts);

  final GlobalKey key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: ProviderScope(
      overrides: <Override>[
        authProvider.overrideWith(_PreviewAuth.new),
        networkStatusStreamProvider
            .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
        companyContextProvider.overrideWith(_FakeContext.new),
        custodyOverviewProvider.overrideWith(_FakeOverview.new),
        custodyTodayMovementsProvider
            .overrideWith((Ref ref) async => _fakeMovements()),
        allStockRequestsProvider
            .overrideWith((Ref ref) async => <StockRequest>[]),
        mainTreasuryBalanceProvider.overrideWith((Ref ref) async => 10929.05),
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
        home: const CustodyPage(embedded: false),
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
    await File(path).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  testWidgets('custody hub mobile', (WidgetTester tester) async {
    await _shoot(
      tester,
      const Size(390, 844),
      '/downloads/hub-mobile.png',
    );
  });

  testWidgets('custody hub desktop', (WidgetTester tester) async {
    await _shoot(
      tester,
      const Size(1440, 900),
      '/downloads/hub-desktop.png',
    );
  });
}
