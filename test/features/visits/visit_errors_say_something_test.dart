// رسالة الخطأ ما تتكررش، والرقم المجهول ما يبقاش صفر.
//
// حاجتين اتشافوا على 1257:
//   * «تعذّر تحميل الخطة» كانت بتطلع مرتين ورا بعض (العنوان والرسالة نفس النص).
//   * شرايط الأيام السبعة كانت بتعرض 0 وقت الفشل، زي العدّادات الكبيرة قبل
//     ما تتصلح — «0» بتتقرا «مفيش زيارات» بدل «مش عارف».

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
import 'package:hesabi/features/visits/presentation/widgets/visit_widgets.dart';

final Company _company = Company(
  id: 'co-1',
  name: 'شركة النور',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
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

class _FakeReps extends SalesRepsNotifier {
  @override
  Future<List<SalesRep>> build() async => const <SalesRep>[];
}

class _FailingRepo extends VisitsRepository {
  _FailingRepo() : super(null);

  @override
  Future<List<VisitPlanRow>> plan({
    required String companyId,
    required DateTime day,
    String? salesRepId,
  }) async =>
      throw const VisitsException(message: 'خطأ غير معروف');

  @override
  Future<List<VisitDayStat>> week({
    required String companyId,
    required DateTime start,
    String? salesRepId,
  }) async =>
      throw const VisitsException(message: 'خطأ غير معروف');
}

void main() {
  testWidgets('شريط الأسبوع بيعرض شرطة لما الرقم مش معروف',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: VisitWeekStrip(
              start: DateTime(2026, 12, 19),
              stats: const <VisitDayStat>[],
              selectedDay: DateTime(2026, 12, 22),
              unknown: true,
              onSelect: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0'), findsNothing);
    expect(find.text('—'), findsNWidgets(7));
  });

  testWidgets('رسالة الخطأ ما بتتكررش — العنوان مرة واحدة',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_ReadyContext.new),
          salesRepsProvider.overrideWith(_FakeReps.new),
          visitsRepositoryProvider.overrideWithValue(_FailingRepo()),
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

    // العنوان مرة واحدة، والرسالة تحته نص مختلف يفهم منه المستخدم يعمل إيه.
    expect(find.text('تعذّر تحميل الخطة'), findsOneWidget);
    expect(
      find.text('جرّب تاني. لو المشكلة استمرت، اقفل الشاشة وافتحها من جديد.'),
      findsOneWidget,
    );
  });
}
