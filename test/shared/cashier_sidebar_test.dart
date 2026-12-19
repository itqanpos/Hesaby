// الكاشير يشوف بنود السايد بار اللي شغله بس. الاختبار بيرسم الدرج الحقيقي
// بعضو كاشير بالافتراضيات، ويتأكد إن الباقي مش موجود خالص.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/app_config/app_config_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/domain/entities/member_permission.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/l10n/app_localizations.dart';
import 'package:hesabi/shared/layouts/app_navigation.dart';

final DateTime _now = DateTime(2026, 12, 19);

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

CompanyMember _member(String role, List<String> denied) => CompanyMember(
      id: 'member-1',
      companyId: 'company-1',
      userId: 'user-1',
      role: role,
      isActive: true,
      deniedPermissions: denied,
      createdAt: _now,
      updatedAt: _now,
      displayName: 'سيد',
    );

class _FakeContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        branches: <Branch>[_branch],
        currentBranch: _branch,
      );
}

class _FakeMember extends CurrentMemberNotifier {
  _FakeMember(this.member);
  final CompanyMember member;

  @override
  Future<CompanyMember?> build() async => member;
}

class _FakeConfig extends AppConfigNotifier {
  @override
  Future<AdminAppConfig> build() async => AdminAppConfig.defaults();
}

class _FakeAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

/// الدرج نفسه جوه Scaffold، عشان منحتاجش نفتح قايمة الهيدر.
Widget _app(CompanyMember member) {
  final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext ctx, GoRouterState state) =>
            const Scaffold(body: AppDrawer()),
      ),
    ],
  );

  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_FakeContext.new),
      currentMemberProvider.overrideWith(() => _FakeMember(member)),
      appConfigProvider.overrideWith(_FakeConfig.new),
      authProvider.overrideWith(_FakeAuth.new),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.light(),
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

Future<void> _pumpDrawer(WidgetTester tester, CompanyMember member) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(_app(member));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('الكاشير بيشوف بنود شغله بس', (WidgetTester tester) async {
    await _pumpDrawer(
      tester,
      _member(MemberRole.cashier, MemberPermission.cashierDefaults),
    );

    for (final String label in <String>[
      'لوحة التحكم',
      'نقطة البيع',
      'الفواتير',
      'المرتجعات',
      'الخزنة',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }

    for (final String label in <String>[
      'المنتجات',
      'المخزون',
      'المشتريات',
      'طلبات توريد البضاعة',
      'العملاء',
      'الموردون',
      'الفريق',
      'المحاسبة',
      'التقارير',
      'الإعدادات',
    ]) {
      expect(find.text(label), findsNothing, reason: label);
    }
  });

  testWidgets('المالك بيشوف كل البنود', (WidgetTester tester) async {
    await _pumpDrawer(tester, _member(MemberRole.owner, const <String>[]));

    for (final String label in <String>[
      'نقطة البيع',
      'المنتجات',
      'المخزون',
      'المشتريات',
      'العملاء',
      'الموردون',
      'الفريق',
      'المحاسبة',
      'التقارير',
      'الإعدادات',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
  });
}
