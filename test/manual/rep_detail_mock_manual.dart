// رندر شاشة تفاصيل المندوب على الموبايل والويندوز — للفحص البصري فقط.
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
import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/pages/rep_custody_detail_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/features/reports/domain/entities/inventory_reports.dart';
import 'package:hesabi/features/reports/presentation/providers/reports_providers.dart';
import 'package:hesabi/features/targets/domain/entities/rep_target_info.dart';
import 'package:hesabi/features/targets/presentation/providers/targets_providers.dart';

class _FakeValuation extends StockValuationNotifier {
  @override
  Future<StockValuationReport> build() async => const StockValuationReport(
        items: <StockValuationItem>[
          StockValuationItem(
            productId: 'p1',
            productName: 'أرز أبو كاس 5 كجم',
            quantityOnHand: 24,
            averageCost: 92,
            totalValue: 2208,
            warehouseQty: 24,
            custodyQty: 0,
          ),
          StockValuationItem(
            productId: 'p2',
            productName: 'زيت عافية 1 لتر',
            quantityOnHand: 36,
            averageCost: 47,
            totalValue: 1692,
            warehouseQty: 36,
            custodyQty: 0,
          ),
          StockValuationItem(
            productId: 'p3',
            productName: 'سكر ناعم 1 كجم',
            quantityOnHand: 18,
            averageCost: 21,
            totalValue: 378,
            warehouseQty: 18,
            custodyQty: 0,
          ),
          StockValuationItem(
            productId: 'p4',
            productName: 'شاي العروسة 250 جم',
            quantityOnHand: 2,
            averageCost: 20,
            totalValue: 40,
            warehouseQty: 2,
            custodyQty: 0,
          ),
        ],
        totalValue: 4318,
        totalQuantity: 80,
      );
}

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

CustodyRepSummary _rep() => CustodyRepSummary(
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
    );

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
        custodyRepStockLedgerProvider.overrideWith((Ref ref, String id) async =>
            <CustodyStockMovement>[
              CustodyStockMovement(
                id: 's1',
                movedAt: DateTime(2026, 12, 27, 12, 10),
                movementType: 'transfer_in',
                quantity: 4,
                unitCost: 85,
                value: 340,
                balanceAfter: 4318,
              ),
              CustodyStockMovement(
                id: 's2',
                movedAt: DateTime(2026, 12, 27, 9, 5),
                movementType: 'transfer_in',
                quantity: 25,
                unitCost: 48,
                value: 1200,
                balanceAfter: 3978,
              ),
              CustodyStockMovement(
                id: 's3',
                movedAt: DateTime(2026, 12, 26, 21, 15),
                movementType: 'return_in',
                quantity: 2,
                unitCost: 20,
                value: 40,
                balanceAfter: 2778,
              ),
            ]),
        custodyRepCollectionProvider.overrideWith((Ref ref, String id) async =>
            const CustodyCollectionSummary(
              customersCount: 3,
              collectionsTotal: 1240,
            )),
        custodyRepLedgerProvider.overrideWith((Ref ref, String id) async =>
            <CustodyLedgerEntry>[
              CustodyLedgerEntry(
                id: 'c1',
                transactionDate: DateTime(2026, 12, 27, 12, 10),
                direction: 'out',
                amount: 600,
                sourceType: 'custody_transfer_out',
              ),
            ]),
        warehouseStockProvider.overrideWith((Ref ref, String id) async =>
            const <WarehouseStockItem>[
              WarehouseStockItem(
                productId: 'p1',
                productName: 'أرز أبو كاس 5 كجم',
                unitName: 'كجم',
                quantityOnHand: 24,
              ),
              WarehouseStockItem(
                productId: 'p2',
                productName: 'زيت عافية 1 لتر',
                unitName: 'لتر',
                quantityOnHand: 36,
              ),
              WarehouseStockItem(
                productId: 'p3',
                productName: 'سكر ناعم 1 كجم',
                unitName: 'كجم',
                quantityOnHand: 18,
              ),
              WarehouseStockItem(
                productId: 'p4',
                productName: 'شاي العروسة 250 جم',
                unitName: 'جم',
                quantityOnHand: 2,
              ),
            ]),
        stockValuationProvider.overrideWith(_FakeValuation.new),
        repTargetProvider.overrideWith((Ref ref, String id) async =>
            RepTargetInfo(
              target: 60000,
              commissionRate: 2.5,
              currentMonth: 'ديسمبر',
              currentGrossSales: 41200,
              currentReturns: 0,
              currentNetSales: 41200,
              currentInvoices: 96,
              daysInMonth: 31,
              daysElapsed: 27,
              monthlyHistory: const <RepMonthlyPerformance>[],
            )),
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
        home: RepCustodyDetailPage(rep: _rep()),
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
  testWidgets('rep detail mobile', (WidgetTester tester) async {
    await _shoot(tester, const Size(390, 844), '/downloads/rep-detail-mobile.png');
  });

  testWidgets('rep detail mobile full', (WidgetTester tester) async {
    await _shoot(
      tester,
      const Size(390, 1800),
      '/downloads/rep-detail-mobile-full.png',
    );
  });

  testWidgets('rep detail desktop', (WidgetTester tester) async {
    await _shoot(tester, const Size(1440, 900), '/downloads/rep-detail-desktop.png');
  });
}
