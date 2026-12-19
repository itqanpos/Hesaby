// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/stock_count_warehouse_manual.dart
//
// شاشة جلسات الجرد على 390×844: الضغط على «جرد جديد» بيسأل على المخزن قبل ما
// الجلسة تتفتح — الجرد بقى لمخزن واحد، مش لرصيد الفرع كله.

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
import 'package:hesabi/features/inventory/domain/entities/stock_count.dart';
import 'package:hesabi/features/inventory/presentation/pages/stock_count_sessions_page.dart';
import 'package:hesabi/features/inventory/presentation/providers/inventory_providers.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';
import 'package:hesabi/features/warehouses/presentation/providers/warehouse_providers.dart';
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
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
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

class _FakePosWarehouse extends PosWarehouseController {
  @override
  Future<PosWarehouseState> build(PosWarehouseScope arg) async {
    return const PosWarehouseState(
      warehouses: _warehouses,
      selected: WarehouseOption(
        id: 'wh-main',
        name: 'المخزن الرئيسي',
        kind: 'main',
        branchId: 'branch-1',
        isDefault: true,
      ),
    );
  }
}

/// جلسات جرد سابقة، عشان الشاشة تبان زي ما هي في الاستخدام.
class _FakeSessions extends StockCountSessionsNotifier {
  @override
  Future<List<StockCountSession>> build(StockCountSessionsArgs arg) async {
    return <StockCountSession>[
      StockCountSession(
        id: 's1',
        companyId: 'company-1',
        branchId: 'branch-1',
        status: StockCountStatus.confirmed,
        notes: 'جرد آخر الشهر',
        warehouseId: 'wh-main',
        startedAt: DateTime(2026, 12, 14, 20, 10),
        confirmedAt: DateTime(2026, 12, 14, 21, 2),
        createdAt: DateTime(2026, 12, 14, 20, 10),
        updatedAt: DateTime(2026, 12, 14, 21, 2),
      ),
      StockCountSession(
        id: 's2',
        companyId: 'company-1',
        branchId: 'branch-1',
        status: StockCountStatus.draft,
        notes: null,
        warehouseId: 'wh-second',
        startedAt: DateTime(2026, 12, 18, 9, 30),
        createdAt: DateTime(2026, 12, 18, 9, 30),
        updatedAt: DateTime(2026, 12, 18, 9, 30),
      ),
    ];
  }
}

Widget _app() {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      currentMemberProvider.overrideWith(_FakeCurrentMember.new),
      appConfigProvider.overrideWith(_FakeAppConfig.new),
      authProvider.overrideWith(_FakeAuth.new),
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      isOnlineProvider.overrideWith((Ref ref) => true),
      posWarehouseProvider.overrideWith(_FakePosWarehouse.new),
      companyWarehousesProvider.overrideWith(
        (Ref ref, String companyId) async => _warehouses,
      ),
      stockCountSessionsProvider.overrideWith(_FakeSessions.new),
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
      home: const StockCountSessionsPage(),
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

  testWidgets('count sessions screen', (WidgetTester tester) async {
    await _pump(tester, size, _app());
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/stock_count_sessions_390x844.png'),
    );
  });

  testWidgets('count warehouse picker', (WidgetTester tester) async {
    await _pump(tester, size, _app());

    await tester.tap(find.text('جرد جديد').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/stock_count_warehouse_picker_390x844.png'),
    );
  });
}
