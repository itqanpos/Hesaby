// مشترك بين اختبارات التنقّل: شركة/عضو/إعدادات وهميين، وراوتر بنفس مسارات
// المحاسبة الحقيقية، عشان الاختبار يشتغل على شاشة المحاسبة الحقيقية.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi/app/router.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/app_config/app_config_provider.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/accounting/domain/entities/unposted_cash.dart';
import 'package:hesabi/features/accounting/presentation/pages/accounting_hub_page.dart';
import 'package:hesabi/features/accounting/presentation/providers/accounting_providers.dart';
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
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/l10n/app_localizations.dart';

final DateTime _now = DateTime(2026, 12, 17);

final Company testCompany = Company(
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

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[testCompany],
        currentCompany: testCompany,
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
  Future<Shift?> build() async => null;
}

/// شاشة فرعية بسيطة بنفس مسار الراوت الحقيقي.
Widget navStubPage(String title) {
  return Scaffold(appBar: AppBar(title: Text(title)), body: Text(title));
}

/// راوتر بمسارات المحاسبة الحقيقية، وشاشة المحاسبة **الحقيقية** على /accounting.
/// [subPageBuilder] بيبني الصفحة الفرعية اللي الراوت بيروح لها.
GoRouter navAccountingRouter({
  required Widget Function(BuildContext context) subPageBuilder,
}) {
  GoRoute stub(String path, String name, String title) => GoRoute(
        path: path,
        name: name,
        builder: (BuildContext context, GoRouterState state) => navStubPage(title),
      );
  GoRoute sub(String path, String name) => GoRoute(
        path: path,
        name: name,
        builder: (BuildContext context, GoRouterState state) =>
            subPageBuilder(context),
      );

  return GoRouter(
    initialLocation: AppRouter.accountingPath,
    routes: <RouteBase>[
      GoRoute(
        path: AppRouter.accountingPath,
        name: AppRouter.accountingName,
        builder: (BuildContext context, GoRouterState state) =>
            const AccountingHubPage(),
      ),
      stub(AppRouter.accountingChartPath, AppRouter.accountingChartName,
          'دليل الحسابات'),
      stub(AppRouter.accountingJournalPath, AppRouter.accountingJournalName,
          'دفتر اليومية'),
      stub(AppRouter.accountingManualEntryPath,
          AppRouter.accountingManualEntryName, 'قيد يدوي'),
      stub(AppRouter.accountingErrorsPath, AppRouter.accountingErrorsName,
          'أخطاء الترحيل'),
      stub(AppRouter.accountingOpeningPath, AppRouter.accountingOpeningName,
          'الأرصدة الافتتاحية'),
      stub(AppRouter.accountingLedgerPath, AppRouter.accountingLedgerName,
          'دفتر الأستاذ'),
      sub(AppRouter.accountingTrialBalancePath,
          AppRouter.accountingTrialBalanceName),
      stub(AppRouter.accountingBalanceSheetPath,
          AppRouter.accountingBalanceSheetName, 'الميزانية'),
    ],
  );
}

Widget navTestApp(GoRouter router) {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      currentMemberProvider.overrideWith(_FakeCurrentMember.new),
      appConfigProvider.overrideWith(_FakeAppConfig.new),
      authProvider.overrideWith(_FakeAuth.new),
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      pendingStockRequestsCountProvider.overrideWith((Ref ref) => 0),
      isOnlineProvider.overrideWith((Ref ref) => true),
      networkStatusStreamProvider
          .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
      notificationsLiveProvider.overrideWithValue(null),
      customersLiveProvider.overrideWithValue(null),
      fiscalYearStartProvider.overrideWith((Ref ref) async => 1),
      unpostedCashProvider
          .overrideWith((Ref ref) async => const <UnpostedCashRow>[]),
    ],
    child: MaterialApp.router(
      routerConfig: router,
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
    ),
  );
}
