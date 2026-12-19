// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/pos_unit_sheet_warehouse_manual.dart
//
// ورقة اختيار الوحدة على ٣٩٠×٨٤٤: نفس المنتج ونفس الكمية (٢٠) في اللقطتين،
// والفرق بس المخزن المختار.
//   * مخزن المحل التاني (فيه ١٠) → الفحص بيمنع: «المتاح … ١٠ بس».
//   * المخزن الرئيسي (فيه ٢٦٩٦٠) → السطر بيتضاف للسلة.
// قبل التصليح كان الفحص على مجموع الفرع (٢٦٩٧٠)، فالحالتين كانوا بيعدّوا.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_unit_selector_sheet.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/product_unit.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';
import 'package:hesabi/l10n/app_localizations.dart';

const String _cairoDir = 'assets/fonts';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
    final File file = File('$_cairoDir/$name');
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  for (final String path in <String>[
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/f347/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/flutter/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    final File icons = File(path);
    if (!icons.existsSync()) continue;
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List bytes) => ByteData.sublistView(bytes)),
    );
    await materialIcons.load();
    break;
  }
}

ThemeData _cairoTheme() {
  final ThemeData base = AppTheme.light();
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Cairo'),
  );
}

final DateTime _now = DateTime(2026, 12, 19);

final Company _company = Company(
  id: 'company-1',
  name: 'شركة محمد',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final Branch _branch = Branch(
  id: 'branch-1',
  companyId: 'company-1',
  name: 'الفرع الرئيسي',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

const List<WarehouseOption> _warehouses = <WarehouseOption>[
  WarehouseOption(
    id: 'wh-main',
    name: 'المخزن الرئيسي',
    kind: 'main',
    branchId: 'branch-1',
    isDefault: true,
  ),
  WarehouseOption(
    id: 'wh-second',
    name: 'مخزن المحل التاني',
    kind: 'main',
    branchId: 'branch-1',
  ),
];

final Unit _piece = Unit(
  id: 'unit-1',
  companyId: 'company-1',
  name: 'قطعة',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final Product _product = Product(
  id: 'p-1',
  companyId: 'company-1',
  defaultUnitId: 'unit-1',
  name: 'شاي العروسة ٢٥٠ جم',
  costPrice: 12,
  sellingPrice: 18,
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

const Map<String, Map<String, double>> _stockByWarehouse =
    <String, Map<String, double>>{
  'wh-main': <String, double>{'p-1': 26960},
  'wh-second': <String, double>{'p-1': 10},
};

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        branches: <Branch>[_branch],
        currentBranch: _branch,
      );
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[_piece];
}

class _FakeProductUnits extends ProductUnitsNotifier {
  @override
  Future<List<ProductUnit>> build(String arg) async => const <ProductUnit>[];
}

class _FakePosWarehouse extends PosWarehouseController {
  _FakePosWarehouse(this._selectedId);

  final String _selectedId;

  @override
  Future<PosWarehouseState> build(PosWarehouseScope arg) async {
    final WarehouseOption selected =
        _warehouses.firstWhere((WarehouseOption w) => w.id == _selectedId);
    return PosWarehouseState(warehouses: _warehouses, selected: selected);
  }
}

Widget _app(String warehouseId) {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      unitsProvider.overrideWith(_FakeUnits.new),
      productUnitsProvider.overrideWith(_FakeProductUnits.new),
      posWarehouseProvider.overrideWith(() => _FakePosWarehouse(warehouseId)),
      warehouseStockProvider.overrideWith(
        (Ref ref, String id) async => _stockByWarehouse[id],
      ),
    ],
    child: MaterialApp(
      theme: _cairoTheme(),
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const _Host(),
    ),
  );
}

/// شاشة صغيرة بتفتح الشيت، وبتعرض السلة تحته عشان يبان السطر اللي اتضاف.
class _Host extends ConsumerWidget {
  const _Host();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PosCart cart = ref.watch(posCartProvider);
    final List<PosCartLine> lines = cart.lines;
    return Scaffold(
      appBar: AppBar(title: const Text('نقطة البيع')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FilledButton(
              onPressed: () => showPosUnitSelectorSheet(
                context: context,
                product: _product,
              ),
              child: const Text('بيع «شاي العروسة» بالوحدة'),
            ),
            const SizedBox(height: 16),
            Text(
              lines.isEmpty ? 'السلة فاضية' : 'في السلة ${lines.length} سطر',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final PosCartLine line in lines)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${line.productName} — ${line.quantity} ${line.unitName}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _pump(WidgetTester tester, Size size, Widget child) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(child);
  await tester.pumpAndSettle();
}

/// بيفتح الشيت ويكتب كمية ٢٠ ويضغط «أضف للسلة».
Future<void> _openAndTryTwenty(WidgetTester tester) async {
  await tester.tap(find.byType(FilledButton));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, '20');
  await tester.pumpAndSettle();
  await tester.tap(find.text(L10n.current.addToCart));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  const Size size = Size(390, 844);

  testWidgets('unit sheet blocks 20 on the 10-stock warehouse',
      (WidgetTester tester) async {
    await _pump(tester, size, _app('wh-second'));
    await _openAndTryTwenty(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_unit_sheet_blocked_390x844.png'),
    );
  });

  testWidgets('unit sheet allows 20 on the main warehouse',
      (WidgetTester tester) async {
    await _pump(tester, size, _app('wh-main'));
    await _openAndTryTwenty(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_unit_sheet_allowed_390x844.png'),
    );
  });
}
