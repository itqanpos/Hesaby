// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/pos_badge_warehouse_manual.dart
//
// شاشة نقطة البيع على 390×844 (نفس مقاس التليفون) في وسط بحث، عشان بادج
// الكمية على كارت الصنف يبان. البيانات نفس سيناريو اختبار طارق: فرع فيه مخزنين
// رئيسيين، صنف ٢٦٩٦٠ في الأول و١٠ في التاني (المجموع ٢٦٩٧٠). اللقطتين بنفس
// البيانات، الفرق بس المخزن المختار في الشريحة.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/app_config/app_config_provider.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/features/pos/presentation/pages/pos_mobile_layout.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_search_notifier.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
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

final CompanyMember _member = CompanyMember(
  id: 'member-1',
  companyId: 'company-1',
  userId: 'user-1',
  role: 'owner',
  isActive: true,
  deniedPermissions: const <String>[],
  createdAt: _now,
  updatedAt: _now,
  displayName: 'محمد',
  email: 'mohamed@example.com',
);

final Shift _shift = Shift(
  id: 'shift-1',
  companyId: 'company-1',
  cashierId: 'user-1',
  openedAt: _now,
  openingBalance: 0,
  status: 'open',
  branchId: 'branch-1',
  userId: 'user-1',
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

Product _product(String id, String name, double price) => Product(
      id: id,
      companyId: 'company-1',
      defaultUnitId: 'unit-1',
      name: name,
      costPrice: price * 0.7,
      sellingPrice: price,
      isActive: true,
      createdAt: _now,
      updatedAt: _now,
    );

final List<Product> _products = <Product>[
  _product('p-1', 'شاي العروسة ٢٥٠ جم', 18),
  _product('p-2', 'سكر ناعم ١ كجم', 26),
  _product('p-3', 'زيت عافية ١ لتر', 72),
];

/// رصيد كل مخزن لوحده — نفس أرقام القاعدة.
const Map<String, Map<String, double>> _stockByWarehouse =
    <String, Map<String, double>>{
  'wh-main': <String, double>{'p-1': 26960, 'p-2': 0, 'p-3': 0},
  'wh-second': <String, double>{'p-1': 0, 'p-2': 10, 'p-3': 5},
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

class _FakeCurrentMember extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => _member;
}

class _FakeAppConfig extends AppConfigNotifier {
  @override
  Future<AdminAppConfig> build() async => AdminAppConfig.defaults();
}

class _FakeAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift;
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => const <Unit>[];
}

class _FakeSearch extends PosSearchNotifier {
  @override
  PosSearchState build() => const PosSearchState(query: 'شاي');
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
      currentMemberProvider.overrideWith(_FakeCurrentMember.new),
      appConfigProvider.overrideWith(_FakeAppConfig.new),
      authProvider.overrideWith(_FakeAuth.new),
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      isOnlineProvider.overrideWith((Ref ref) => true),
      unitsProvider.overrideWith(_FakeUnits.new),
      posSearchProvider.overrideWith(_FakeSearch.new),
      posSearchResultsProvider.overrideWithValue(
        AsyncData<List<Product>>(_products),
      ),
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
      home: Scaffold(
        appBar: AppBar(
          title: const Text('نقطة البيع'),
          actions: <Widget>[
            IconButton(
              tooltip: 'الإعدادات',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () {},
            ),
          ],
        ),
        body: const PosMobileLayout(),
      ),
    ),
  );
}

Future<void> _pump(WidgetTester tester, Size size, Widget child) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(child);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  const Size size = Size(390, 844);

  testWidgets('badge on main warehouse', (WidgetTester tester) async {
    await _pump(tester, size, _app('wh-main'));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_badge_main_warehouse_390x844.png'),
    );
  });

  testWidgets('badge on second warehouse', (WidgetTester tester) async {
    await _pump(tester, size, _app('wh-second'));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_badge_second_warehouse_390x844.png'),
    );
  });
}
