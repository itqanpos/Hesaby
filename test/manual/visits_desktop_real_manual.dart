// رندر شاشة «الزيارات» الحقيقية على الويندوز (1366×768) — للفحص البصري.
//
// مش معاينة مرسومة: الشاشة نفسها `VisitsPage` بتشتغل بـ`isDeskLayout` على
// مقاس الويندوز، والمزوّدات الحقيقية بتقرا من مستودع وهمي.
//
// الأرقام: 12 زيارة (5 اتعملت + 7 متبقية) على 4 مناديب.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

VisitPlanRow _row(
  String id,
  String customer,
  String repId,
  String rep,
  double balance,
  String status,
  int daysAgo,
) =>
    VisitPlanRow.fromMap(<String, dynamic>{
      'plan_id': id,
      'plan_date': _day.toIso8601String(),
      'sales_rep_id': repId,
      'sales_rep_name': rep,
      'customer_id': 'c-$id',
      'customer_name': customer,
      'balance': balance,
      'last_visit_at': _day.subtract(Duration(days: daysAgo)).toIso8601String(),
      'source': 'auto',
      'status': status,
    });

final List<VisitPlanRow> _plan = <VisitPlanRow>[
  // أحمد سيد: 3 اتعملت + 1 متبقية
  _row('p1', 'سوبر ماركت النور', 'r1', 'أحمد سيد', 1250, 'done', 0),
  _row('p2', 'بقالة الأمانة', 'r1', 'أحمد سيد', 430.5, 'done', 1),
  _row('p3', 'مخبز الصفا', 'r1', 'أحمد سيد', 0, 'done', 2),
  _row('p4', 'صيدلية العزبي', 'r1', 'أحمد سيد', 780, 'planned', 3),
  // منى فتحي: 1 اتعملت + 2 متبقية
  _row('p5', 'محل الوفاء', 'r2', 'منى فتحي', 2100, 'done', 0),
  _row('p6', 'سوبر ماركت الرحمة', 'r2', 'منى فتحي', 95, 'planned', 4),
  _row('p7', 'بقالة الحرمين', 'r2', 'منى فتحي', 0, 'planned', 9),
  // خالد فؤاد: 1 اتعملت + 2 متبقية
  _row('p8', 'مخبز البركة', 'r3', 'خالد فؤاد', 640, 'done', 1),
  _row('p9', 'سوبر ماركت الأمانة', 'r3', 'خالد فؤاد', 310.25, 'planned', 6),
  _row('p10', 'محل الحرية', 'r3', 'خالد فؤاد', 0, 'planned', 12),
  // سارة عبد الله: 0 اتعملت + 2 متبقية
  _row('p11', 'بقالة النخيل', 'r4', 'سارة عبد الله', 1875, 'planned', 0),
  _row('p12', 'مخبز السلام', 'r4', 'سارة عبد الله', 120, 'planned', 5),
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
        VisitDayStat(day: _day, planned: 12, done: 5, collected: 3130.75),
      ];

  @override
  Future<List<VisitFollowupRow>> followups({
    required String companyId,
    int days = 7,
    String? salesRepId,
  }) async =>
      <VisitFollowupRow>[
        VisitFollowupRow.fromMap(<String, dynamic>{
          'kind': 'due',
          'sales_rep_id': 'r2',
          'sales_rep_name': 'منى فتحي',
          'customer_id': 'c-f1',
          'customer_name': 'سوبر ماركت الرحمة',
          'balance': 95,
          'last_visit_at':
              _day.subtract(const Duration(days: 21)).toIso8601String(),
          'last_outcome': 'collection',
          'in_today_plan': true,
        }),
        VisitFollowupRow.fromMap(<String, dynamic>{
          'kind': 'missed',
          'sales_rep_id': 'r3',
          'sales_rep_name': 'خالد فؤاد',
          'customer_id': 'c-f2',
          'customer_name': 'محل الحرية',
          'balance': 0,
          'plan_id': 'p10',
          'plan_date': _day.subtract(const Duration(days: 7)).toIso8601String(),
          'last_outcome': 'refused',
          'in_today_plan': false,
        }),
      ];

  @override
  Future<List<VisitHistoryRow>> history({
    required String companyId,
    DateTime? from,
    DateTime? to,
    String? salesRepId,
  }) async =>
      <VisitHistoryRow>[
        VisitHistoryRow.fromMap(<String, dynamic>{
          'id': 'v1',
          'sales_rep_id': 'r1',
          'sales_rep_name': 'أحمد سيد',
          'customer_id': 'c-p1',
          'customer_name': 'سوبر ماركت النور',
          'visit_date':
              _day.subtract(const Duration(hours: 3)).toIso8601String(),
          'outcome': 'collection',
          'invoice_number': 'INV-1042',
          'payment_amount': 1250,
        }),
        VisitHistoryRow.fromMap(<String, dynamic>{
          'id': 'v2',
          'sales_rep_id': 'r2',
          'sales_rep_name': 'منى فتحي',
          'customer_id': 'c-p5',
          'customer_name': 'محل الوفاء',
          'visit_date':
              _day.subtract(const Duration(days: 1)).toIso8601String(),
          'outcome': 'sale',
          'invoice_number': 'INV-1038',
          'payment_amount': 0,
        }),
      ];
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  String out, {
  TargetPlatform platform = TargetPlatform.windows,
}) async {
  debugDefaultTargetPlatformOverride = platform;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.runAsync(() async {
    await (FontLoader('Cairo')
          ..addFont(File('assets/fonts/Cairo-Regular.ttf')
              .readAsBytes()
              .then(ByteData.sublistView))
          ..addFont(File('assets/fonts/Cairo-Bold.ttf')
              .readAsBytes()
              .then(ByteData.sublistView)))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(
              File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                  .readAsBytes()
                  .then(ByteData.sublistView)))
        .load();
  });
  final GlobalKey key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(key: key, child: _app()));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  await tester.runAsync(() async {
    final RenderRepaintBoundary boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage();
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/downloads/$out').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  testWidgets('visits desktop (real screen)', (tester) async {
    await _pump(tester, const Size(1366, 768), 'visits-desktop-real.png');
  });

  testWidgets('visits desktop narrow (1024)', (tester) async {
    await _pump(tester, const Size(1024, 768), 'visits-desktop-1024.png');
  });

  testWidgets('visits phone (unchanged)', (tester) async {
    await _pump(
      tester,
      const Size(390, 844),
      'visits-phone-real.png',
      platform: TargetPlatform.android,
    );
  });

  testWidgets('preview visits desktop (real screen)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader('Cairo')
            ..addFont(File('assets/fonts/Cairo-Regular.ttf')
                .readAsBytes()
                .then(ByteData.sublistView))
            ..addFont(File('assets/fonts/Cairo-Bold.ttf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(
                File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                    .readAsBytes()
                    .then(ByteData.sublistView)))
          .load();
    });

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: _app()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/visits-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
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
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const VisitsPage(),
      ),
    );
