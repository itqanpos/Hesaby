// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/header_rule_manual.dart
//
// ريندر لقاعدة الهيدر: صفحة فرعية (رجوع + إجراءات، مفيش ☰) وصفحة رئيسية
// (☰ موجود والدراور شغّال). البيانات كلها مصطنعة — الأرقام مش من قاعدة
// الإنتاج، والحاجة الوحيدة اللي بنقيسها هي شكل الشريط.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/app_config/admin_app_config.dart';
import 'package:hesabi/core/app_config/app_config_provider.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/features/notifications/presentation/providers/notifications_live_provider.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/reports/presentation/pages/reports_hub_page.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/sales/presentation/seller_names.dart';
import 'package:hesabi/l10n/app_localizations.dart';

const String _companyId = 'company-1';
final DateTime _day = DateTime(2026, 12, 17, 16, 10);

Future<void> _loadFonts() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(path);
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();

  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File iconFile = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final FontLoader icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
}

final Company _company = Company(
  id: _companyId,
  name: 'شركة اختبار',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _day,
  updatedAt: _day,
);

final Branch _branch = Branch(
  id: 'branch-1',
  companyId: _companyId,
  name: 'الرئيسي',
  isActive: true,
  createdAt: _day,
  updatedAt: _day,
);

final CompanyMember _member = CompanyMember(
  id: 'member-1',
  companyId: _companyId,
  userId: 'user-1',
  role: 'owner',
  isActive: true,
  deniedPermissions: const <String>[],
  createdAt: _day,
  updatedAt: _day,
  displayName: 'أحمد',
  email: 'ahmed@example.com',
);

final Shift _shift = Shift(
  id: 'shift-1',
  companyId: _companyId,
  cashierId: 'user-1',
  openedAt: _day,
  openingBalance: 0,
  status: 'open',
  branchId: 'branch-1',
  userId: 'user-1',
);

Sale _confirmedSale() => Sale(
      id: 'sale-1',
      companyId: _companyId,
      branchId: 'branch-1',
      saleDate: _day,
      status: SaleStatus.confirmed,
      subtotal: 320,
      discount: 0,
      taxAmount: 0,
      total: 320,
      paidAmount: 200,
      paymentStatus: PaymentStatus.partial,
      createdAt: _day,
      updatedAt: _day,
      customerId: 'customer-1',
      invoiceNumber: 'INV-2026-0151',
      createdBy: 'user-1',
      confirmedAt: _day,
    );

Customer _customer() => Customer(
      id: 'customer-1',
      companyId: _companyId,
      name: 'عميل نقدي',
      balance: 0,
      isActive: true,
      createdAt: _day,
      updatedAt: _day,
    );

class _Sales extends SalesNotifier {
  _Sales(this.rows);
  final List<Sale> rows;
  @override
  Future<List<Sale>> build() async => rows;
}

class _Customers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => <Customer>[_customer()];
}

class _Products extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => <Product>[
        Product(
          id: 'p1',
          companyId: _companyId,
          name: 'أرز مصري 5 كيلو',
          sku: 'RICE-5',
          defaultUnitId: 'u1',
          costPrice: 120,
          sellingPrice: 160,
          isActive: true,
          createdAt: _day,
          updatedAt: _day,
        ),
      ];
}

class _Units extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[
        Unit(
          id: 'u1',
          companyId: _companyId,
          name: 'كيس',
          symbol: 'كيس',
          isActive: true,
          createdAt: _day,
          updatedAt: _day,
        ),
      ];
}

class _Items extends SaleItemsNotifier {
  @override
  Future<List<SaleItem>> build(String saleId) async => <SaleItem>[
        SaleItem(
          id: 'item-1',
          companyId: _companyId,
          saleId: saleId,
          productId: 'p1',
          unitId: 'u1',
          quantity: 2,
          unitPrice: 160,
          lineTotal: 320,
          createdAt: _day,
          updatedAt: _day,
        ),
      ];
}

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        branches: <Branch>[_branch],
        currentBranch: _branch,
      );
}

class _CurrentMember extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => _member;
}

class _AppConfig extends AppConfigNotifier {
  @override
  Future<AdminAppConfig> build() async => AdminAppConfig.defaults();
}

class _ActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift;
}

List<Override> _overrides() => <Override>[
      salesProvider.overrideWith(() => _Sales(<Sale>[_confirmedSale()])),
      saleByIdProvider.overrideWith(
        (Ref ref, String saleId) => Future<Sale>.value(_confirmedSale()),
      ),
      salePaymentsProvider.overrideWith((Ref ref, String saleId) async {
        return <SalePayment>[const SalePayment(amount: 200, method: 'cash')];
      }),
      saleItemsProvider.overrideWith(_Items.new),
      customersProvider.overrideWith(_Customers.new),
      productsProvider.overrideWith(_Products.new),
      unitsProvider.overrideWith(_Units.new),
      authProvider.overrideWith(_Auth.new),
      companyContextProvider.overrideWith(_CompanyContext.new),
      currentMemberProvider.overrideWith(_CurrentMember.new),
      appConfigProvider.overrideWith(_AppConfig.new),
      activeShiftProvider.overrideWith(_ActiveShift.new),
      pendingStockRequestsCountProvider.overrideWith((Ref ref) => 0),
      isOnlineProvider.overrideWith((Ref ref) => true),
      saleSellerNamesProvider.overrideWithValue(
        const <String, String>{'user-1': 'أحمد مصطفي'},
      ),
      notificationsLiveProvider.overrideWithValue(null),
      customersLiveProvider.overrideWithValue(null),
    ];

Widget _wrap(Widget home, {GlobalKey<NavigatorState>? navKey}) {
  return ProviderScope(
    overrides: _overrides(),
    child: MaterialApp(
      navigatorKey: navKey,
      theme: AppTheme.light().copyWith(
        textTheme: AppTheme.light().textTheme.apply(fontFamily: 'Cairo'),
      ),
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    ),
  );
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('sub page — invoice detail pushed (back + actions only)', (
    WidgetTester tester,
  ) async {
    await _loadFonts();
    _phone(tester);
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      _wrap(
        const ReportsHubPage(),
        navKey: navKey,
      ),
    );
    await tester.pumpAndSettle();

    navKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const SaleDetailPage(saleId: 'sale-1'),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/header-sub-invoice-390.png'),
    );
  });

  testWidgets('primary page — reports hub at the root (menu + drawer)', (
    WidgetTester tester,
  ) async {
    await _loadFonts();
    _phone(tester);

    await tester.pumpWidget(_wrap(const ReportsHubPage()));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/header-primary-reports-390.png'),
    );
  });
}
