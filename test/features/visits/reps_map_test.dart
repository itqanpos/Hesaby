// مواقع الزيارات: **دبوس لكل زيارة عندها إحداثيات**، والزيارة اللي من غير
// موقع بتظهر في القايمة تحت الخريطة — مش بتختفي ومش بتتحط عند (0,0).
//
// الـfake بيحاكي `get_company_visit_points`: نداء واحد للشركة، والزيارات
// اللي بلا إحداثيات بترجع بـlat/lng = null.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/presentation/providers/sales_rep_providers.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/pages/reps_map_page.dart';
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

SalesRep _rep(String id, String name) => SalesRep(
      id: id,
      companyId: 'co-1',
      userId: 'u-$id',
      fullName: name,
      repType: 'custody',
      branchId: 'b-1',
      branchName: 'الفرع الرئيسي',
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
  Future<List<SalesRep>> build() async => <SalesRep>[
        _rep('r1', 'طارق'),
        _rep('r2', 'محمود'),
      ];
}


List<VisitPoint> _points() => <VisitPoint>[
      VisitPoint(
        visitId: 'v1',
        repId: 'r1',
        repName: 'طارق',
        customerName: 'أحمد محمود السيد',
        at: DateTime(2026, 12, 22, 10, 30),
        latitude: 31.040948,
        longitude: 31.378470,
        outcome: 'تم البيع',
      ),
      VisitPoint(
        visitId: 'v2',
        repId: 'r1',
        repName: 'طارق',
        customerName: 'بقالة النور',
        at: DateTime(2026, 12, 22, 9, 5),
        latitude: 31.053900,
        longitude: 31.376700,
        outcome: 'العميل مقفول',
      ),
      // من غير إحداثيات — بتظهر في القايمة، مش على الخريطة.
      VisitPoint(
        visitId: 'v3',
        repId: 'r2',
        repName: 'محمود',
        customerName: 'سوبر ماركت الأمانة',
        at: DateTime(2026, 12, 21, 16, 40),
        outcome: 'متابعة',
      ),
    ];

void main() {
  testWidgets('زيارة بلا إحداثيات بتظهر في القايمة مش على الخريطة',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_ReadyContext.new),
          salesRepsProvider.overrideWith(_FakeReps.new),
          // نداء واحد للشركة — الشاشة بتقرا من الـprovider ده بس.
          visitPointsProvider.overrideWith(
            (Ref ref, VisitRangeQuery q) async => _points(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: RepsMapPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // العدّاد بيفصل اللي بموقع عن اللي من غيره.
    expect(find.text('2 زيارة بموقع · 1 من غير موقع مسجّل'), findsOneWidget);

    // الزيارة اللي من غير موقع موجودة بالنص الصريح، مش مختفية.
    expect(find.textContaining('سوبر ماركت الأمانة'), findsWidgets);
    expect(find.textContaining('الموقع مش متسجل'), findsWidgets);

    // والزيارات اللي بموقع ليها دبوس/عنوان على الخريطة كمان.
    expect(find.textContaining('أحمد محمود السيد'), findsWidgets);
  });

  testWidgets('مفيش زيارات خالص: رسالة فاضية واضحة', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_ReadyContext.new),
          salesRepsProvider.overrideWith(_FakeReps.new),
          visitPointsProvider.overrideWith(
            (Ref ref, VisitRangeQuery q) async => const <VisitPoint>[],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: RepsMapPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مفيش زيارات في الفترة دي'), findsOneWidget);
  });
}
