// قاعدة الهيدر اللي محمد قررها:
//   - صفحة رئيسية (مفيش زرار رجوع): زرار القايمة ☰ موجود والدراور شغّال.
//   - صفحة فرعية (فيها زرار رجوع): رجوع + إجراءات وبس — مفيش ☰، ومفيش
//     `Scaffold.drawer` أصلاً، فالسحب من الجنب كمان بيتقفل.

import 'package:flutter/material.dart';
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
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/l10n/app_localizations.dart';
import 'package:hesabi/shared/layouts/app_shell.dart';
import 'package:hesabi/shared/layouts/page_action.dart';

final DateTime _now = DateTime(2026, 12, 17);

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

/// شاشة بالشكل اللي كل الشاشات بتبعته: `AppShell` + `AppBar` + إجراءات.
Widget _screen(String title, {required bool withActions}) {
  return AppShell(
    appBar: AppBar(title: Text(title)),
    pageActions: withActions
        ? <PageAction>[
            PageAction(label: 'طباعة', icon: Icons.print_outlined, onSelected: () {}),
            PageAction(label: 'CSV', icon: Icons.table_chart_outlined, onSelected: () {}),
          ]
        : const <PageAction>[],
    body: const Center(child: Text('محتوى')),
  );
}

Widget _app(Widget home) {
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
    ],
    child: MaterialApp(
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
      home: home,
    ),
  );
}

/// أول `Scaffold` من فوق في الشجرة (اللي اتبنى آخر واحد).
Scaffold _topScaffold(WidgetTester tester) =>
    tester.widget<Scaffold>(find.byType(Scaffold).last);

void main() {
  testWidgets('صفحة رئيسية: زرار القايمة موجود والدراور مفتوح',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(_screen('الرئيسية', withActions: true)));
    await tester.pumpAndSettle();

    expect(_topScaffold(tester).drawer, isNotNull,
        reason: 'الصفحة الرئيسية لازم يبقى فيها دراور');
    expect(find.bySemanticsLabel('القائمة'), findsOneWidget,
        reason: 'زرار القايمة لازم يظهر في الصفحة الرئيسية');
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('صفحة فرعية: رجوع + إجراءات، مفيش قايمة ولا دراور',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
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
        ],
        child: MaterialApp(
          navigatorKey: navKey,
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
          home: _screen('الرئيسية', withActions: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    navKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            _screen('فاتورة INV-2026-0151', withActions: true),
      ),
    );
    await tester.pumpAndSettle();

    final Scaffold top = _topScaffold(tester);
    expect(top.drawer, isNull,
        reason: 'من غير Scaffold.drawer السحب من الجنب كمان بيتقفل');
    expect(find.bySemanticsLabel('القائمة'), findsNothing,
        reason: 'الصفحة اللي فيها زرار رجوع مالهاش زرار قايمة');
    expect(find.byType(BackButton), findsOneWidget,
        reason: 'زرار الرجوع لازم يفضل');
    expect(find.text('فاتورة INV-2026-0151'), findsOneWidget);
  });
}
