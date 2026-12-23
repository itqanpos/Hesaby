// عدادات «خطة اليوم» لازم تقرا بعد ما الخطة تتولد، وممنوع تقول صفر لما الرقم
// مش معروف.
//
// السيرفر الحقيقي:
//   * `get_company_visit_plan` بتولّد صفوف `rep_visit_plan` وهي بتتقرا
//     (`ensure_rep_visit_plan` جواها).
//   * `get_company_visit_week` بتعدّ الصفوف الموجودة بس — مش بتولّد.
// فلو نداء الأسبوع سبق نداء الخطة: 7 أيام أصفار، والقايمة بعدها فيها 8.
// الـfake هنا بيحاكي ده بالحرف: الخطة بتتحفظ في «القاعدة» أول ما تتنادى،
// والأسبوع بيعدّ اللي موجود.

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

VisitPlanRow _row(int index, DateTime day) => VisitPlanRow.fromMap(
      <String, dynamic>{
        'plan_id': 'plan-$index',
        'plan_date': DateUtils.dateOnly(day).toIso8601String(),
        'sales_rep_id': 'rep-1',
        'sales_rep_name': 'طارق',
        'customer_id': 'cust-$index',
        'customer_name': 'عميل $index',
        'balance': 0,
        'source': 'auto',
        'status': 'planned',
      },
    );

/// «القاعدة» + الدالتين. الأسبوع بيعدّ اللي في القاعدة، والخطة هي اللي بتملاها.
class _LazyPlanServer extends VisitsRepository {
  _LazyPlanServer({this.planDelay = Duration.zero}) : super(null);

  /// تأخير مصطنع على الخطة، عشان نجبر السباق اللي بيحصل على الإنتاج.
  final Duration planDelay;

  final Map<DateTime, int> _rows = <DateTime, int>{};
  int weekCalls = 0;
  int planCalls = 0;

  @override
  Future<List<VisitPlanRow>> plan({
    required String companyId,
    required DateTime day,
    String? salesRepId,
  }) async {
    planCalls++;
    if (planDelay > Duration.zero) {
      await Future<void>.delayed(planDelay);
    }
    // ensure_rep_visit_plan: الصفوف بتتولد هنا أول مرة.
    _rows[DateUtils.dateOnly(day)] ??= 8;
    return <VisitPlanRow>[for (int i = 0; i < 8; i++) _row(i, day)];
  }

  @override
  Future<List<VisitDayStat>> week({
    required String companyId,
    required DateTime start,
    String? salesRepId,
  }) async {
    weekCalls++;
    return <VisitDayStat>[
      for (int i = 0; i < 7; i++)
        VisitDayStat(
          day: DateUtils.dateOnly(start.add(Duration(days: i))),
          planned: _rows[DateUtils.dateOnly(start.add(Duration(days: i)))] ?? 0,
          done: 0,
          collected: 0,
        ),
    ];
  }
}

/// بيرجّع أسبوع كامل بس بيوم مش مطابق (زي فرق توقيت): الأرقام موجودة لكن
/// مفيش صف لليوم المختار.
class _MismatchedWeekServer extends _LazyPlanServer {
  @override
  Future<List<VisitDayStat>> week({
    required String companyId,
    required DateTime start,
    String? salesRepId,
  }) async {
    return <VisitDayStat>[
      for (int i = 0; i < 7; i++)
        VisitDayStat(
          day: DateUtils.dateOnly(start.add(Duration(days: i + 30))),
          planned: 8,
          done: 3,
          collected: 100,
        ),
    ];
  }
}

Widget _page(VisitsRepository repository) {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_ReadyContext.new),
      salesRepsProvider.overrideWith(_FakeReps.new),
      visitsRepositoryProvider.overrideWithValue(repository),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: VisitsPage(),
      ),
    ),
  );
}

Future<void> _pumpPage(WidgetTester tester, VisitsRepository repository) async {
  tester.view.physicalSize = const Size(390, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_page(repository));
  await tester.pumpAndSettle();
  while (tester.takeException() != null) {}
}

int? _plannedOnScreen(WidgetTester tester) {
  final VisitStatsRow row =
      tester.widget<VisitStatsRow>(find.byType(VisitStatsRow));
  return row.stat?.planned;
}

void main() {
  testWidgets('العدادات بتستنى الخطة تتولد قبل ما تعدّ', (
    WidgetTester tester,
  ) async {
    final _LazyPlanServer server = _LazyPlanServer();
    await _pumpPage(tester, server);

    // القايمة فيها 8، والعداد لازم يقول 8 — مش 0.
    expect(_plannedOnScreen(tester), 8);
    // والخطة اتنادات فعلًا (يعني الأسبوع استناها).
    expect(server.planCalls, greaterThan(0));
    // كارت «الخطة» مكتوب فيه 8 (و«اتعملت 0» قيمة حقيقية من السيرفر، مش كدب).
    expect(
      find.descendant(
        of: find.byType(VisitStatsRow),
        matching: find.text('8'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('السباق: الخطة بتتأخر عن الأسبوع، والعداد بيفضل صح', (
    WidgetTester tester,
  ) async {
    // الأسبوع بيرد أسرع من الخطة بكتير — نفس اللي بيحصل على الإنتاج.
    final _LazyPlanServer server =
        _LazyPlanServer(planDelay: const Duration(milliseconds: 400));
    await _pumpPage(tester, server);

    expect(_plannedOnScreen(tester), 8);
  });

  testWidgets('يوم مش مطابق: «—» بدل صفر كاذب', (
    WidgetTester tester,
  ) async {
    await _pumpPage(tester, _MismatchedWeekServer());

    expect(_plannedOnScreen(tester), isNull);
    // العدادات بتقول «مش عارف»…
    expect(
      find.descendant(
        of: find.byType(VisitStatsRow),
        matching: find.text('—'),
      ),
      findsNWidgets(3),
    );
    // …ومش «صفر».
    expect(
      find.descendant(
        of: find.byType(VisitStatsRow),
        matching: find.text('0'),
      ),
      findsNothing,
    );
    // وشريط الأيام كله «—» برضه.
    expect(
      find.descendant(
        of: find.byType(VisitWeekStrip),
        matching: find.text('0'),
      ),
      findsNothing,
    );
  });
}
