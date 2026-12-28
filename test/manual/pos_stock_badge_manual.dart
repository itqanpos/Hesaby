// رندر نتايج بحث نقطة البيع على الموبايل — للفحص البصري فقط.
//
// بيشتغل مرتين: على الكود القديم (فيه اسم المخزن في الشيب) وعلى الجديد
// (الرقم بس) عشان قبل/بعد.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_results_list.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';

class _FakeContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() {
    final DateTime now = DateTime(2026, 12, 1);
    final Company company = Company(
      id: 'c1',
      name: 'سوبر ماركت الأمانة',
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    final Branch branch = Branch(
      id: 'b1',
      companyId: 'c1',
      name: 'الفرع الرئيسي',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    return CompanyContextState(
      status: CompanyContextStatus.ready,
      companies: <Company>[company],
      currentCompany: company,
      branches: <Branch>[branch],
      currentBranch: branch,
    );
  }
}

class _FakeWarehouse extends PosWarehouseController {
  @override
  Future<PosWarehouseState> build(PosWarehouseScope arg) async =>
      const PosWarehouseState(
        selected: WarehouseOption(
          id: 'w1',
          name: 'المخزن الرئيسي',
          kind: 'main',
        ),
      );
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => const <Unit>[];
}

Product _p(String id, String name, double price) => Product(
      id: id,
      companyId: 'c1',
      defaultUnitId: 'u1',
      name: name,
      costPrice: price * 0.8,
      sellingPrice: price,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

const _teal = Color(0xff0f7b6c);

Future<void> _loadFonts() async {
  await (FontLoader('Cairo')
        ..addFont(File('assets/fonts/Cairo-Regular.ttf')
            .readAsBytes()
            .then(ByteData.sublistView))
        ..addFont(File('assets/fonts/Cairo-Bold.ttf')
            .readAsBytes()
            .then(ByteData.sublistView)))
      .load();
  await (FontLoader('MaterialIcons')
        ..addFont(File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
            .readAsBytes()
            .then(ByteData.sublistView)))
      .load();
}

void main() {
  testWidgets('نتايج البحث — موبايل', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 700);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(_loadFonts);

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: <Override>[
            companyContextProvider.overrideWith(_FakeContext.new),
            unitsProvider.overrideWith(_FakeUnits.new),
            posSearchResultsProvider.overrideWith(
              (Ref ref) => AsyncData<List<Product>>(<Product>[
                _p('p1', 'أرز أبو كاس 5 كجم', 28),
                _p('p2', 'دقيق فاخر 1 كجم', 28),
                _p('p3', 'زيادي المكرونة', 9.5),
                _p('p4', 'زيادي جهينة', 9),
              ]),
            ),
            posStockMapProvider.overrideWith(
              (Ref ref, String branchId) async => <String, double>{
                'p1': 24,
                'p2': 30,
                'p3': 60,
                'p4': 59,
              },
            ),
            posWarehouseProvider.overrideWith(_FakeWarehouse.new),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: 'Cairo',
              colorScheme: ColorScheme.fromSeed(seedColor: _teal)
                  .copyWith(surface: Colors.white),
              scaffoldBackgroundColor: const Color(0xfff5f7f7),
            ),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(8),
                child: PosResultsList(compact: true),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final String out = Platform.environment['POS_BADGE_OUT'] ??
        '/downloads/pos-badge-after.png';
    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File(out).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
