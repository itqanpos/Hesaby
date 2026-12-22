// معاينات شاشة «مواقع الزيارات» من التطبيق الحقيقي:
//   VISITS_MAP_GOLDENS=1 flutter test test/manual/visits_map_render_manual.dart --update-goldens
//
// ملاحظة: بلاطات OpenStreetMap محتاجة نت، فالمعاينة بتطلع بخلفية خريطة فاضية.
// اللي بيتشاف هنا: التخطيط · الفلاتر · الدبابيس · القايمة اللي تحت.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/presentation/providers/sales_rep_providers.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/pages/reps_map_page.dart';
import 'package:hesabi/features/visits/presentation/providers/visits_providers.dart';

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

final Company _company = Company(
  id: 'co-1',
  name: 'شركة محمد',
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
      branchName: 'المنصورة',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _Ctx extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
      );
}

class _Reps extends SalesRepsNotifier {
  @override
  Future<List<SalesRep>> build() async => <SalesRep>[
        _rep('r1', 'طارق'),
        _rep('r2', 'محمود'),
        _rep('r3', 'سيد'),
      ];
}

final List<VisitPoint> _visits = <VisitPoint>[
  VisitPoint(
    visitId: 'v1',
    repId: 'r1',
    repName: 'طارق',
    customerName: 'سوبر ماركت الوفاء',
    at: DateTime(2026, 12, 22, 10, 24),
    latitude: 31.0409,
    longitude: 31.3785,
    outcome: 'sale',
  ),
  VisitPoint(
    visitId: 'v2',
    repId: 'r2',
    repName: 'محمود',
    customerName: 'شركة الأمانة للتوزيع',
    at: DateTime(2026, 12, 22, 9, 58),
    latitude: 31.0455,
    longitude: 31.3900,
    outcome: 'collection',
  ),
  VisitPoint(
    visitId: 'v3',
    repId: 'r3',
    repName: 'سيد',
    customerName: 'بقالة الحاج سيد',
    at: DateTime(2026, 12, 22, 9, 31),
    latitude: 31.0350,
    longitude: 31.3700,
    outcome: 'no_sale',
  ),
  VisitPoint(
    visitId: 'v4',
    repId: 'r1',
    repName: 'طارق',
    customerName: 'مؤسسة النور',
    at: DateTime(2026, 12, 22, 8, 47),
    latitude: 31.0501,
    longitude: 31.3650,
    outcome: 'sale',
  ),
  VisitPoint(
    visitId: 'v5',
    repId: 'r2',
    repName: 'محمود',
    customerName: 'سوبر ماركت الأمانة',
    at: DateTime(2026, 12, 22, 8, 12),
  ),
  VisitPoint(
    visitId: 'v6',
    repId: 'r3',
    repName: 'سيد',
    customerName: 'محل الحاج فتحي',
    at: DateTime(2026, 12, 21, 16, 40),
  ),
];

Widget _app() => ProviderScope(
      overrides: <Override>[
        companyContextProvider.overrideWith(_Ctx.new),
        salesRepsProvider.overrideWith(_Reps.new),
        visitPointsProvider.overrideWith(
          (Ref ref, VisitRangeQuery q) async => _visits,
        ),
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
    );

void main() {
  final bool enabled = Platform.environment['VISITS_MAP_GOLDENS'] == '1';

  setUpAll(_loadFonts);

  for (final Size size in <Size>[const Size(390, 844), const Size(1366, 900)]) {
    testWidgets('map ${size.width.toInt()}', (WidgetTester tester) async {
      if (!enabled) return;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/visits_map_${size.width.toInt()}.png'),
      );
    });
  }
}
