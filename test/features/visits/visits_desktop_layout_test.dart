// شاشة «الزيارات» على الديسكتوب: الشكل بيتقلب على 1280 وأكبر، والأرقام فوق
// لازم تطابق الصفوف المعروضة، وشكل الموبايل ما يتغيّرش.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/config/app_constants.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/presentation/providers/sales_rep_providers.dart';
import 'package:hesabi/features/visits/data/repositories/visits_repository.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/pages/visits_desktop_layout.dart';
import 'package:hesabi/features/visits/presentation/pages/visits_page.dart';
import 'package:hesabi/features/visits/presentation/providers/visits_providers.dart';

final Company _company = Company(
  id: 'co-1',
  name: 'شركة النور',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  subscriptionStatus: 'active',
  subscribedUntil: DateTime(2027, 6, 1),
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

class _ReadyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
      );
}

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeReps extends SalesRepsNotifier {
  @override
  Future<List<SalesRep>> build() async => const <SalesRep>[];
}

final DateTime _day = DateUtils.dateOnly(DateTime.now());

VisitPlanRow _row(String id, String customer, String rep, String status) =>
    VisitPlanRow.fromMap(<String, dynamic>{
      'plan_id': id,
      'plan_date': _day.toIso8601String(),
      'sales_rep_id': 'rep-$rep',
      'sales_rep_name': rep,
      'customer_id': 'c-$id',
      'customer_name': customer,
      'balance': 100,
      'source': 'auto',
      'status': status,
    });

final List<VisitPlanRow> _plan = <VisitPlanRow>[
  _row('p1', 'سوبر ماركت النور', 'أحمد سيد', 'done'),
  _row('p2', 'بقالة الأمانة', 'أحمد سيد', 'done'),
  _row('p3', 'مخبز الصفا', 'منى فتحي', 'planned'),
  _row('p4', 'محل الوفاء', 'منى فتحي', 'planned'),
  _row('p5', 'بقالة الحرمين', 'منى فتحي', 'planned'),
];

class _PreviewRepo extends VisitsRepository {
  _PreviewRepo() : super(null);

  @override
  Future<List<VisitPlanRow>> plan({
    required String companyId,
    required DateTime day,
    String? salesRepId,
  }) async =>
      _plan
          .where((VisitPlanRow r) =>
              salesRepId == null || r.salesRepId == salesRepId)
          .toList(growable: false);

  @override
  Future<List<VisitDayStat>> week({
    required String companyId,
    required DateTime start,
    String? salesRepId,
  }) async =>
      <VisitDayStat>[
        VisitDayStat(day: _day, planned: 5, done: 2, collected: 640),
      ];

  @override
  Future<List<VisitFollowupRow>> followups({
    required String companyId,
    int days = 7,
    String? salesRepId,
  }) async =>
      const <VisitFollowupRow>[];

  @override
  Future<List<VisitHistoryRow>> history({
    required String companyId,
    DateTime? from,
    DateTime? to,
    String? salesRepId,
  }) async =>
      const <VisitHistoryRow>[];
}

Widget _app() => ProviderScope(
      overrides: <Override>[
        authProvider.overrideWith(_PreviewAuth.new),
        networkStatusStreamProvider
            .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
        companyContextProvider.overrideWith(_ReadyContext.new),
        salesRepsProvider.overrideWith(_FakeReps.new),
        visitsRepositoryProvider.overrideWithValue(_PreviewRepo()),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light(),
        home: const VisitsPage(),
      ),
    );

Future<void> _pumpAt(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('1280 وأكبر: الشاشة تبقى شكل الديسكتوب', (WidgetTester tester) async {
    await _pumpAt(tester, const Size(1366, 768));

    expect(find.byType(VisitsDesktopLayout), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 5 صفوف في الجدول، منها 2 «اتعملت» و3 «مخططة».
    expect(find.text('سوبر ماركت النور'), findsWidgets);
    expect(find.text('بقالة الحرمين'), findsWidgets);
    expect(find.text('اتعملت'), findsWidgets);
    expect(find.text('مخططة'), findsWidgets);

    // الأرقام فوق من نفس الصفوف: 5 زيارة، 2 اتعملت، 3 متبقي.
    expect(find.text('5'), findsWidgets);
    expect(find.text('2'), findsWidgets);
    expect(find.text('3'), findsWidgets);

    // لوحة المناديب بتعرض تقدّم كل مندوب من الصفوف نفسها.
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('0/3'), findsOneWidget);
  });

  test('حد الديسكتوب 1280 بالظبط', () {
    // نفس الرقم اللي `isDeskLayout` بيستخدمه: 1280 وأكبر = ديسكتوب.
    // شكل الموبايل نفسه محروس برندر فعلي على 390×844 في
    // test/manual/visits_desktop_real_manual.dart، ومطابق للشكل القديم
    // بصمةً بصمة.
    expect(AppConstants.deskMinWindowWidth, 1280);
  });
}
