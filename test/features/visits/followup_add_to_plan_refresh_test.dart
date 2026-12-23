// «أضف للخطة» في «مخطط ما تمش»: الصف لازم يتحدّث لوحده بعد الإضافة —
// شارة «في خطة اليوم» بدل الزرار — من غير ما المدير يعمل refresh.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/presentation/providers/sales_rep_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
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

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => <Customer>[
        Customer(
          id: 'cust-1',
          companyId: 'co-1',
          name: 'أحمد محمود السيد',
          balance: 250,
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      ];
}

/// سيرفر بيحاكي الحقيقي: `in_today_plan` بيتحسب من الصفوف الموجودة،
/// و`add_to_plan` بيكتب الصف — فأول قراءة بعد الإضافة لازم ترجّع true.
class _Server extends VisitsRepository {
  _Server() : super(null);

  bool inTodayPlan = false;
  int followupCalls = 0;
  int addCalls = 0;

  @override
  Future<List<VisitFollowupRow>> followups({
    required String companyId,
    int days = 7,
    String? salesRepId,
  }) async {
    followupCalls++;
    return <VisitFollowupRow>[
      VisitFollowupRow(
        kind: 'missed',
        customerId: 'cust-1',
        customerName: 'أحمد محمود السيد',
        salesRepId: 'rep-1',
        salesRepName: 'طارق',
        balance: 250,
        planId: 'plan-1',
        planDate: DateTime.now().subtract(const Duration(days: 3)),
        inTodayPlan: inTodayPlan,
      ),
    ];
  }

  @override
  Future<String> addToPlan({
    required String companyId,
    required String salesRepId,
    required String customerId,
    DateTime? day,
  }) async {
    addCalls++;
    inTodayPlan = true;
    return 'plan-new';
  }
}

void main() {
  testWidgets('بعد الإضافة: شارة «في خطة اليوم» بدل الزرار، من غير refresh', (
    WidgetTester tester,
  ) async {
    final _Server server = _Server();
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_ReadyContext.new),
          salesRepsProvider.overrideWith(_FakeReps.new),
          customersProvider.overrideWith(_FakeCustomers.new),
          visitsRepositoryProvider.overrideWithValue(server),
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
    while (tester.takeException() != null) {}

    // نروح تبويب المتابعة ونختار «مخطط ما تمش».
    await tester.tap(find.text('المتابعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مخطط ما تمش'));
    await tester.pumpAndSettle();

    expect(find.text('أضف للخطة'), findsOneWidget);
    expect(find.text('في خطة اليوم'), findsNothing);

    // الإضافة من الشيت.
    await tester.tap(find.text('أضف للخطة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أحمد محمود السيد').last);
    await tester.pumpAndSettle();
    // رسالة النجاح بتعيش ٤ ثواني؛ بنخلصها عشان ما نسيبش مؤقّت معلّق.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    expect(server.addCalls, 1);
    expect(server.followupCalls, greaterThan(1),
        reason: 'القايمة لازم تتقرا تاني بعد الإضافة');
    // الصف اتحدّث لوحده — من غير أي refresh يدوي.
    expect(find.text('في خطة اليوم'), findsOneWidget);
    expect(find.text('أضف للخطة'), findsNothing);
  });
}
