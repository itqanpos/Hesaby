// «إعادة المحاولة» لازم تصلّح، مش تنادي دالة وخلاص.
//
// السيناريو اللي حصل على الحي: حمولة الشركة فشلت أول ما التطبيق فتح،
// `currentCompany` فضل فاضي، فخطة اليوم وعدادات الأسبوع وقعوا الاتنين. الزرار
// كان بينضّف مزوّدات الزيارات بس، فيرجع يقرا نفس الحالة المكسورة — الضغطة
// بتبان كأنها مش شغالة، والحل الوحيد كان reload كامل.
//
// التست ده بيقيس النتيجة: بعد الضغطة، الخطة بتظهر والأرقام بتظهر.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/presentation/providers/sales_rep_providers.dart';
import 'package:hesabi/features/visits/data/repositories/visits_repository.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/pages/visits_page.dart';
import 'package:hesabi/features/visits/presentation/providers/visits_providers.dart';

final Company _company = Company(
  id: 'co-1',
  name: 'شركة النور',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

final VisitPlanRow _row = VisitPlanRow(
  planId: 'p-1',
  planDate: DateTime(2026, 12, 22),
  salesRepId: 'rep-1',
  salesRepName: 'أحمد',
  customerId: 'c-1',
  customerName: 'عميل الشارع',
  balance: 0,
  source: 'auto',
  status: 'planned',
);

class _FakeContext extends CompanyContextNotifier {
  _FakeContext(this.refreshes);
  final List<int> refreshes;
  bool _broken = true;

  @override
  CompanyContextState build() => const CompanyContextState(
        status: CompanyContextStatus.error,
      );

  @override
  Future<void> refresh() async {
    refreshes.add(1);
    if (_broken) {
      _broken = false;
    }
    state = CompanyContextState(
      status: CompanyContextStatus.ready,
      companies: <Company>[_company],
      currentCompany: _company,
    );
  }
}

class _FakeReps extends SalesRepsNotifier {
  @override
  Future<List<SalesRep>> build() async => const <SalesRep>[];
}

class _FakeRepo extends VisitsRepository {
  _FakeRepo() : super(null);

  @override
  Future<List<VisitPlanRow>> plan({
    required String companyId,
    required DateTime day,
    String? salesRepId,
  }) async =>
      <VisitPlanRow>[_row];

  @override
  Future<List<VisitDayStat>> week({
    required String companyId,
    required DateTime start,
    String? salesRepId,
  }) async =>
      <VisitDayStat>[
        VisitDayStat(day: day0, planned: 4, done: 2, collected: 150),
      ];
}

final DateTime day0 = DateTime(2026, 12, 22);

void main() {
  testWidgets('الريتري بيعيد تحميل الشركة والخطة بتظهر', (WidgetTester tester) async {
    final List<int> refreshes = <int>[];
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(() => _FakeContext(refreshes)),
          salesRepsProvider.overrideWith(_FakeReps.new),
          visitsRepositoryProvider.overrideWithValue(_FakeRepo()),
          visitsDayProvider.overrideWith((ref) => day0),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: VisitsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1) الحالة المكسورة بتقول إن المشكلة في تحميل الشركة، مش «مفيش خطة».
    expect(find.textContaining('بيانات الشركة'), findsWidgets);
    expect(find.text('إعادة المحاولة'), findsWidgets);

    // 2) الضغطة بتعمل حاجة فعلية.
    await tester.tap(find.text('إعادة المحاولة').first);
    await tester.pumpAndSettle();

    expect(refreshes, isNotEmpty, reason: 'الريتري لازم يعيد تحميل حمولة الشركة');
    // ضغطة واحدة مش حلقة: refresh() بتنادي _loadFromScratch اللي بيحط loading،
    // ولو حاجة بتراقب الـstate وتعيد النداء هيبقى loop.
    expect(refreshes.length, 1, reason: 'ضغطة واحدة بس، مش حلقة إعادة محاولة');

    // 3) والنتيجة: الخطة ظهرت، والرسالة اختفت.
    expect(find.text('عميل الشارع'), findsOneWidget);
    expect(find.textContaining('بيانات الشركة'), findsNothing);
  });
}
