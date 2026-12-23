// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/visits_remove_and_customer_location_manual.dart
//
// PNGs land in test/manual/goldens/.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/sales/presentation/widgets/customer_location_fields.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/widgets/remove_from_plan_dialog.dart';
import 'package:hesabi/features/visits/presentation/widgets/visit_widgets.dart';
import 'package:hesabi/features/visits/presentation/pages/reps_map_page.dart';
import 'package:hesabi/features/visits/presentation/providers/visits_providers.dart';
import 'package:hesabi/features/visits/data/repositories/visits_repository.dart';
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/presentation/providers/sales_rep_providers.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hesabi/shared/widgets/app_text_field.dart';

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();

  final File icons = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader mi = FontLoader('MaterialIcons');
    mi.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await mi.load();
  }
}

Widget _app(Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F5F7),
        body: Center(child: child),
      ),
    ),
  );
}

Widget _dialogShell({required Widget child}) {
  return SizedBox(
    width: 460,
    child: Material(
      color: Colors.white,
      elevation: 8,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'تعديل عميل',
              style: const TextStyle(
                fontSize: AppFontSize.f18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            const AppTextField(
              label: 'اسم العميل',
              hint: 'أحمد محمود السيد',
            ),
            const SizedBox(height: AppSpacing.s12),
            const AppTextField(
              label: 'الهاتف — اختياري',
              hint: '01012345678',
            ),
            const SizedBox(height: AppSpacing.s12),
            child,
          ],
        ),
      ),
    ),
  );
}

/// تواريخ الـfixture بتتحسب من النهاردة. تاريخ ثابت بيخلي الهارنس يرسم
/// «خطة فاضية» بعد ما اليوم يعدّي (حصل في `remove_from_plan_reload_test`:
/// 2026-12-22 بقت ماضي، والشاشة بتقرا النهاردة).
final DateTime _today = DateUtils.dateOnly(DateTime.now());

VisitPlanRow _row({
  required String id,
  required String name,
  required double balance,
  required String lastVisit,
  required bool done,
}) {
  return VisitPlanRow.fromMap(<String, dynamic>{
    'plan_id': id,
    'plan_date': _today.toIso8601String(),
    'sales_rep_id': 'rep-1',
    'sales_rep_name': 'طارق',
    'customer_id': 'c-$id',
    'customer_name': name,
    'balance': balance,
    'source': 'auto',
    'status': done ? 'done' : 'planned',
    'last_visit_at': null,
  });
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('customer form — location empty', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(520, 900);
    tester.view.devicePixelRatio = 1;
    final TextEditingController lat = TextEditingController();
    final TextEditingController lng = TextEditingController();
    await tester.pumpWidget(_app(_dialogShell(
      child: CustomerLocationFields(
        latitudeController: lat,
        longitudeController: lng,
        resolveCurrentLocation: () async =>
            (latitude: 31.040948, longitude: 31.378470),
        openMap: (_) async => true,
      ),
    )));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/customer_location_empty.png'),
    );
  });

  testWidgets('customer form — location filled', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(520, 900);
    tester.view.devicePixelRatio = 1;
    final TextEditingController lat =
        TextEditingController(text: '31.040948');
    final TextEditingController lng =
        TextEditingController(text: '31.378470');
    await tester.pumpWidget(_app(_dialogShell(
      child: CustomerLocationFields(
        latitudeController: lat,
        longitudeController: lng,
        resolveCurrentLocation: () async =>
            (latitude: 31.040948, longitude: 31.378470),
        openMap: (_) async => true,
      ),
    )));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/customer_location_filled.png'),
    );
  });

  testWidgets('reps map — last visit per rep', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(520, 900);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_MapContext.new),
          salesRepsProvider.overrideWith(_MapReps.new),
          visitsRepositoryProvider.overrideWithValue(_MapRepo()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: RepsMapPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/reps_map.png'),
    );
  });

  testWidgets('visits — remove from plan confirm', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(520, 760);
    tester.view.devicePixelRatio = 1;
    final VisitPlanRow row = _row(
      id: 'p1',
      name: 'أحمد محمود السيد',
      balance: 226.03,
      lastVisit: 'آخر زيارة: 12 ديسمبر',
      done: false,
    );
    await tester.pumpWidget(_app(
      Builder(
        builder: (BuildContext context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 460,
              child: VisitPlanTile(
                row: row,
                onRemove: () => confirmRemoveFromPlan(
                  context,
                  customerName: row.customerName,
                  repName: 'طارق',
                  dateLabel: 'الثلاثاء 22 ديسمبر',
                ),
              ),
            ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('شيل من الخطة'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/visits_remove_confirm.png'),
    );
  });
}

// ---------------------------------------------------------------------------
// خريطة المناديب
// ---------------------------------------------------------------------------

final Company _mapCompany = Company(
  id: 'co-1',
  name: 'شركة النور',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

SalesRep _mapRep(String id, String name) => SalesRep(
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

class _MapContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_mapCompany],
        currentCompany: _mapCompany,
      );
}

class _MapReps extends SalesRepsNotifier {
  @override
  Future<List<SalesRep>> build() async => <SalesRep>[
        _mapRep('r1', 'طارق'),
        _mapRep('r2', 'محمود'),
        _mapRep('r3', 'سيد'),
        _mapRep('r4', 'حسن'),
      ];
}

class _MapRepo extends VisitsRepository {
  _MapRepo() : super(null);

  @override
  Future<RepLastVisit?> lastVisit({
    required String companyId,
    required String salesRepId,
    required String repName,
    int withinDays = 90,
  }) async {
    // (الاسم، خط العرض، خط الطول، كام يوم فات، الساعة) — اليوم بيتحسب من
    // النهاردة عشان «آخر زيارة» تفضل قريبة مهما كان تاريخ التشغيل.
    const Map<String, (String, double, double, int, int)> data =
        <String, (String, double, double, int, int)>{
      'r1': ('أحمد محمود السيد', 31.0409, 31.3785, 1, 10),
      'r2': ('منى عبد الرحمن', 31.0455, 31.3900, 1, 9),
      'r3': ('محمود فتحي', 31.0350, 31.3700, 2, 16),
    };
    final (String, double, double, int, int)? hit = data[salesRepId];
    if (hit == null) {
      return null;
    }
    return RepLastVisit(
      repId: salesRepId,
      repName: repName,
      customerName: hit.$1,
      at: _today.subtract(Duration(days: hit.$4)).add(Duration(hours: hit.$5)),
      latitude: hit.$2,
      longitude: hit.$3,
    );
  }
}
