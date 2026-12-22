// معاينة صف الفلاتر والجدول على ١٠٢٤ قبل/بعد:
//   SALES1024=1 flutter test test/manual/sales_desktop_1024_manual.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/shared/layouts/app_navigation.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/pages/sales_desktop_view.dart';
import 'package:hesabi/features/sales/presentation/dialogs/sales_filter_sheet.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

Sale _sale(int i, {bool cancelled = false}) => Sale(
      id: 'sale-$i',
      companyId: 'co-1',
      branchId: 'b-1',
      customerId: 'c-$i',
      invoiceNumber: 'INV-2026-05${10 + i}',
      saleDate: DateTime(2026, 12, 22, 20 - i, 32),
      status: cancelled ? 'cancelled' : 'confirmed',
      subtotal: 440,
      discount: 0,
      taxAmount: 0,
      total: 440,
      paidAmount: i.isEven ? 440 : 0,
      paymentStatus: i.isEven ? 'paid' : 'unpaid',
      createdBy: 'u-2',
      createdAt: DateTime(2026, 12, 22, 20 - i, 32),
      updatedAt: DateTime(2026, 12, 22, 20 - i, 32),
      cancelledBy: cancelled ? 'u-3' : null,
    );


final Company _company = Company(
  id: 'co-1',
  name: 'سوبر ماركت الأمانة',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

final Branch _branch = Branch(
  id: 'b-1',
  companyId: 'co-1',
  name: 'الفرع الرئيسي',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

final CompanyMember _member = CompanyMember(
  id: 'm-1',
  companyId: 'co-1',
  userId: 'u-1',
  role: 'owner',
  isActive: true,
  deniedPermissions: const <String>[],
  displayName: 'محمد',
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

class _Ctx extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        branches: <Branch>[_branch],
        currentBranch: _branch,
      );
}

class _Member extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => _member;
}

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

Future<void> _fonts() async {
  for (final String family in <String>['Cairo', 'Roboto']) {
    final FontLoader loader = FontLoader(family);
    for (final String p in <String>['assets/fonts/Cairo-Regular.ttf', 'assets/fonts/Cairo-Bold.ttf']) {
      final File f = File(p);
      if (!f.existsSync()) continue;
      loader.addFont(f.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }
  final File icons = File(
      '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final FontLoader mi = FontLoader('MaterialIcons');
    mi.addFont(icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)));
    await mi.load();
  }
}

void main() {
  final bool enabled = Platform.environment['SALES1024'] == '1';
  // rail = الشل الجديد (سكة ٦٨) · full = الشل القديم (٢٦٠) للمقارنة.
  final bool fullShell = Platform.environment['SHELL_MODE'] == 'full';

  setUpAll(() async {
    await initializeDateFormatting('ar_EG', null);
    await _fonts();
  });

  Future<void> render(WidgetTester tester, Size size, String name) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final List<Sale> sales = <Sale>[
      for (int i = 0; i < 12; i++) _sale(i, cancelled: false),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          salesServedFromCacheProvider.overrideWith((Ref ref) => false),
          companyContextProvider.overrideWith(_Ctx.new),
          currentMemberProvider.overrideWith(_Member.new),
          authProvider.overrideWith(_Auth.new),
          isOnlineProvider.overrideWithValue(true),
          pendingStockRequestsCountProvider.overrideWithValue(0),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: const Locale('ar', 'EG'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              backgroundColor: const Color(0xFFF4F6FA),
              // سايدبار وهمي بنفس عرض السايدبار الحقيقي (٢٥٠) عشان المعاينة
              // تبقى بنفس مساحة المحتوى اللي المستخدم شايفها على ١٠٢٤.
              body: Row(
                children: <Widget>[
                  Expanded(
                    child: Padding(
                padding: const EdgeInsets.all(12),
                child: SalesDesktopView(
                  sales: sales,
                  customerNames: <String, String>{
                    for (int i = 0; i < 12; i++) 'c-$i': 'عميل اختبار $i',
                  },
                  sellerNames: const <String, String>{'u-2': 'QA Rep', 'u-3': 'QA Rep 2'},
                  currentUserId: 'u-2',
                  filter: const SalesFilter(dateFilter: SalesDateFilter.all),
                  searchController: TextEditingController(),
                  onSearchChanged: (_) {},
                  onFilterChanged: (_) {},
                  onOpenFilterSheet: () {},
                  onClearAllFilters: () {},
                  onRefresh: () async {},
                  onNewSale: () {},
                  onPrint: (_) {},
                  onShare: (_) {},
                  printingIds: const <String>{},
                  sharingIds: const <String>{},
                  hasMore: false,
                  loadingMore: false,
                  onLoadMore: () {},
                  selectedSaleId: null,
                  onSelect: (_) {},
                  dayTotals: null,
                  uncollected: null,
                  onRetryUncollected: () {},
                ),
                    ),
                  ),
                  // السايدبار الحقيقي بتاع التطبيق — نفس الويدجت، مش رسمة.
                  AppSidebar(collapsed: !fullShell && size.width < 1200),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('1024', (WidgetTester tester) async {
    if (!enabled) return;
    await render(tester, const Size(1024, 800), 'sales_desktop_1024');
  });

  testWidgets('1366', (WidgetTester tester) async {
    if (!enabled) return;
    await render(tester, const Size(1366, 900), 'sales_desktop_1366');
  });
}
