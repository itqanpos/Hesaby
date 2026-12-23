// «شيل من الخطة» لازم يثبت بعد إعادة تحميل كاملة.
//
// الـfake هنا بيحاكي السيرفر الحقيقي، مش الفكرة:
//   * `remove_rep_visit_plan` بتعلّم الصف `cancelled` — **مش بتشيله**.
//   * `get_company_visit_plan` بترجّع `status in ('planned','done')` بس.
//   * `ensure_rep_visit_plan` آخر شرط عندها «مفيش صف بالتاريخ ده» — والصف
//     الملغي لسه موجود، فمفيش توليد بديل.
// عشان كده التست بيتأكد من حاجتين مع بعض: الصف مش رجع في القائمة **و**
// الصف لسه موجود في «القاعدة» بحالة cancelled.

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

/// «القاعدة»: الصفوف بحالاتها. مفيش حذف خالص.
/// اليوم المعروض في الشاشة = `DateUtils.dateOnly(DateTime.now())`. أي تاريخ
/// ثابت هنا بيخلي التست يعدّي يوم ويفشل اليوم اللي بعده (وده اللي حصل: الصف
/// كان متسجل 2026-12-22 والشاشة بقت على 2026-12-23، فالعدّاد رجع `null`).
final DateTime _day = DateUtils.dateOnly(DateTime.now());

class _FakeServer {
  final Map<String, String> status = <String, String>{'plan-1': 'planned'};

  bool get hasRow => status.containsKey('plan-1');
  String? get rowStatus => status['plan-1'];

  List<VisitPlanRow> visibleRows() {
    // نفس فلتر الدالة الحيّة: planned و done بس.
    if (status['plan-1'] != 'planned' && status['plan-1'] != 'done') {
      return const <VisitPlanRow>[];
    }
    return <VisitPlanRow>[
      VisitPlanRow.fromMap(<String, dynamic>{
        'plan_id': 'plan-1',
        'plan_date': _day.toIso8601String(),
        'sales_rep_id': 'rep-1',
        'sales_rep_name': 'طارق',
        'customer_id': 'cust-1',
        'customer_name': 'أحمد محمود السيد',
        'balance': 0,
        'source': 'auto',
        'status': status['plan-1'],
      }),
    ];
  }
}

class _ServerRepo extends VisitsRepository {
  _ServerRepo(this.server) : super(null);

  final _FakeServer server;

  @override
  Future<List<VisitPlanRow>> plan({
    required String companyId,
    required DateTime day,
    String? salesRepId,
  }) async =>
      server.visibleRows();

  @override
  Future<List<VisitDayStat>> week({
    required String companyId,
    required DateTime start,
    String? salesRepId,
  }) async {
    // العدّاد بيتبع نفس اللي القاعدة هترجّعه: الصف الملغي مش محسوب.
    final List<VisitPlanRow> visible = server.visibleRows();
    return <VisitDayStat>[
      VisitDayStat(
        day: _day,
        planned: visible.length,
        done: 0,
        collected: 0,
      ),
    ];
  }

  @override
  Future<void> removePlanRow(String planId) async {
    // بالظبط اللي الدالة الحيّة بتعمله.
    server.status[planId] = 'cancelled';
  }
}

Widget _page(_FakeServer server) {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_ReadyContext.new),
      salesRepsProvider.overrideWith(_FakeReps.new),
      visitsRepositoryProvider.overrideWithValue(_ServerRepo(server)),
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

void main() {
  testWidgets('بعد الشيل: الصف مش بيرجع بعد إعادة تحميل كاملة، ولسه cancelled',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final _FakeServer server = _FakeServer();

    await tester.pumpWidget(_page(server));
    await tester.pumpAndSettle();
    expect(find.text('أحمد محمود السيد'), findsOneWidget);
    expect(await _plannedOnScreenWhenReady(tester), 1);

    // ١) الشيل من الزرار، والتأكيد
    await tester.tap(find.byTooltip('شيل من الخطة'));
    await tester.pumpAndSettle();
    expect(find.text('شيل العميل من الخطة؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'شيل'));
    await tester.pumpAndSettle();

    // ٢) الصف مش معروض **والعدّاد نزل** — من غير reload
    expect(find.text('أحمد محمود السيد'), findsNothing);
    expect(await _plannedOnScreenWhenReady(tester), 0);

    // ٣) الصف **لسه موجود** في القاعدة ومعلَّم cancelled — مش متشال
    expect(server.hasRow, isTrue);
    expect(server.rowStatus, 'cancelled');

    // ٤) إعادة تحميل كاملة من الصفر: الشاشة بتتبني من جديد وتقرا تاني
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(_page(server));
    await tester.pumpAndSettle();

    expect(find.text('أحمد محمود السيد'), findsNothing);
    expect(server.rowStatus, 'cancelled');
    expect(await _plannedOnScreenWhenReady(tester), 0);
  });
}

/// الرقم اللي الشاشة بتقوله دلوقتي في «الخطة»، بعد ما نستنى يوصل.
///
/// `visitsWeekProvider` غير متزامن، وصفر `pumpAndSettle` مش ضمانة إنه خلص:
/// لو الفريم الأخير طلع قبل ما القيمة توصل، `stat` بيفضل `null` والتست بيفشل
/// بـ«Expected 1, Actual null» على رن بطيء وبيعدّي على رن سريع.
/// بنستنى بعدد فريمات محدود — مش انتظار مفتوح — وبعدها بنرجع القيمة زي ما هي
/// عشان التست يفشل لو القيمة ما وصلتش أصلًا.
Future<int?> _plannedOnScreenWhenReady(WidgetTester tester) async {
  for (int i = 0; i < 60; i++) {
    final int? planned = _plannedOnScreen(tester);
    if (planned != null) return planned;
    await tester.pump(const Duration(milliseconds: 50));
  }
  return _plannedOnScreen(tester);
}

/// الرقم اللي الشاشة بتقوله دلوقتي في «الخطة».
int? _plannedOnScreen(WidgetTester tester) {
  final VisitStatsRow row = tester.widget<VisitStatsRow>(
    find.byType(VisitStatsRow),
  );
  return row.stat?.planned;
}
