// test/features/custody/rep_detail_back_test.dart
//
// زر الرجوع في صفحة تفاصيل المندوب.
//
// الشاشة بتتفتح من قايمة العهد بـ`goNamed`، و`go` بيستبدل الستاك: مفيش صفحة
// تحتها، فـ`Navigator.maybePop` (اللي `BackButton` بينده) بيرجع false والزرار
// كان بيبان ميت — على الموبايل (زرار الشريط) وعلى الديسكتوب (سهم الهيدر).

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi/app/theme/app_theme.dart';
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
import 'package:hesabi/features/custody/domain/entities/custody_dashboard.dart';
import 'package:hesabi/features/custody/domain/entities/custody_ledger_entry.dart';
import 'package:hesabi/features/custody/presentation/pages/rep_custody_detail_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/features/notifications/presentation/providers/notifications_live_provider.dart';
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/l10n/app_localizations.dart';

final DateTime _now = DateTime(2026, 12, 27);

final Company _company = Company(
  id: 'company-1',
  name: 'شركة اختبار',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final Branch _branch = Branch(
  id: 'branch-1',
  companyId: 'company-1',
  name: 'الرئيسي',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final CompanyMember _member = CompanyMember(
  id: 'member-1',
  companyId: 'company-1',
  userId: 'user-1',
  role: 'owner',
  isActive: true,
  deniedPermissions: const <String>[],
  createdAt: _now,
  updatedAt: _now,
  displayName: 'أحمد',
  email: 'ahmed@example.com',
);

final Shift _shift = Shift(
  id: 'shift-1',
  companyId: 'company-1',
  cashierId: 'user-1',
  openedAt: _now,
  openingBalance: 0,
  status: 'open',
  branchId: 'branch-1',
  userId: 'user-1',
);

final CustodyRepSummary _rep = CustodyRepSummary(
  salesRepId: 'rep-1',
  userId: 'user-1',
  fullName: 'علي',
  repType: 'custody',
  isProvisioned: true,
  cashBalance: 0,
  totalStockQty: 0,
  distinctProducts: 0,
);

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        branches: <Branch>[_branch],
        currentBranch: _branch,
      );
}

class _FakeCurrentMember extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => _member;
}

class _FakeAppConfig extends AppConfigNotifier {
  @override
  Future<AdminAppConfig> build() async => AdminAppConfig.defaults();
}

class _FakeAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift;
}

Widget _app(GoRouter router) {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      currentMemberProvider.overrideWith(_FakeCurrentMember.new),
      appConfigProvider.overrideWith(_FakeAppConfig.new),
      authProvider.overrideWith(_FakeAuth.new),
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      pendingStockRequestsCountProvider.overrideWith((Ref ref) => 0),
      isOnlineProvider.overrideWith((Ref ref) => true),
      notificationsLiveProvider.overrideWithValue(null),
      customersLiveProvider.overrideWithValue(null),
      custodyRepLedgerProvider('rep-1')
          .overrideWith((Ref ref) async => const <CustodyLedgerEntry>[]),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    ),
  );
}

GoRouter _router() => GoRouter(
      initialLocation: '/custody/reps/rep-1',
      routes: <RouteBase>[
        GoRoute(
          path: '/custody',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: Center(child: Text('قايمة العهد'))),
        ),
        GoRoute(
          path: '/custody/reps/:id',
          builder: (BuildContext context, GoRouterState state) =>
              RepCustodyDetailPage(rep: _rep),
        ),
      ],
    );

void main() {
  testWidgets('موبايل: زرار الرجوع بيرجّع لقايمة العهد',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(_router()));
    await tester.pumpAndSettle();

    expect(find.text('قايمة العهد'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('قايمة العهد'), findsOneWidget,
        reason: 'الرجوع ما وصلش لقايمة العهد');
  });

  testWidgets('ديسكتوب: سهم الهيدر بيرجّع لقايمة العهد',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500 * 2, 950 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(_router()));
    await tester.pumpAndSettle();

    final Finder back = find.byTooltip('رجوع');
    expect(back, findsOneWidget, reason: 'سهم الرجوع مش موجود في هيدر الديسكتوب');
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(find.text('قايمة العهد'), findsOneWidget,
        reason: 'الرجوع ما وصلش لقايمة العهد');
  });
}
