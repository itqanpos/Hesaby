// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/pos_warehouse_selector_manual.dart
//
// شاشة نقطة البيع على 390×844 بشريط المخزن: قبل (من غير شريط) وبعد، ومعاها
// ورقة اختيار المخزن مفتوحة. المخازن والأرصدة بيانات تجريبية بنفس شكل
// الفرع اللي فيه مخزنين رئيسيين.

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
import 'package:hesabi/features/pos/presentation/widgets/pos_warehouse_chip.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';
import 'package:hesabi/features/warehouses/presentation/widgets/pos_warehouse_picker.dart';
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

  // أيقونات Material من SDK اللي شغّال، وإلا الأيقونات بتطلع مربعات فاضية.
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

/// مخزنين رئيسيين في نفس الفرع — نفس حالة محمد.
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

/// نفس تحكم الشاشة، بس على بيانات جاهزة بدل القاعدة.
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

Widget _app({required bool withBar}) {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      currentMemberProvider.overrideWith(_FakeCurrentMember.new),
      appConfigProvider.overrideWith(_FakeAppConfig.new),
      authProvider.overrideWith(_FakeAuth.new),
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      isOnlineProvider.overrideWith((Ref ref) => true),
      posWarehouseProvider.overrideWith(_FakePosWarehouse.new),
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
        body: withBar
            ? const PosMobileLayout()
            : const _PosBodyWithoutBar(),
      ),
    ),
  );
}

/// نفس شاشة البيع قبل الشريط: الشريط الجديد هو الفرق الوحيد.
class _PosBodyWithoutBar extends StatelessWidget {
  const _PosBodyWithoutBar();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _StaticCustomerBar(),
        _StaticSearchField(),
        Expanded(child: _StaticCart()),
      ],
    );
  }
}

class _StaticCustomerBar extends StatelessWidget {
  const _StaticCustomerBar();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.person_outline, color: scheme.primary, size: 22),
            const SizedBox(width: 10),
            Text(
              L10n.current.cashCustomer,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              L10n.current.change,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaticSearchField extends StatelessWidget {
  const _StaticSearchField();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.search, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text(
              L10n.current.searchForAProductOrScanTheBarcode,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaticCart extends StatelessWidget {
  const _StaticCart();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.shopping_cart_outlined,
              size: 44, color: scheme.outlineVariant),
          const SizedBox(height: 8),
          Text(
            L10n.current.cart,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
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

void main() {
  setUpAll(_loadFonts);

  const Size size = Size(390, 844);

  testWidgets('pos before warehouse bar', (WidgetTester tester) async {
    await _pump(tester, size, _app(withBar: false));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_warehouse_before_390x844.png'),
    );
  });

  testWidgets('pos with warehouse bar', (WidgetTester tester) async {
    await _pump(tester, size, _app(withBar: true));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_warehouse_after_390x844.png'),
    );
  });

  testWidgets('warehouse picker sheet', (WidgetTester tester) async {
    await _pump(
      tester,
      size,
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_FakeCompanyContext.new),
          currentMemberProvider.overrideWith(_FakeCurrentMember.new),
          appConfigProvider.overrideWith(_FakeAppConfig.new),
          authProvider.overrideWith(_FakeAuth.new),
          activeShiftProvider.overrideWith(_FakeActiveShift.new),
          isOnlineProvider.overrideWith((Ref ref) => true),
          posWarehouseProvider.overrideWith(_FakePosWarehouse.new),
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
          home: Builder(
            builder: (BuildContext context) {
              return Scaffold(
                appBar: AppBar(title: const Text('نقطة البيع')),
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const _StaticCustomerBar(),
                    const PosWarehouseChip(),
                    const _StaticSearchField(),
                    const Expanded(child: _StaticCart()),
                  ],
                ),
                floatingActionButton: FloatingActionButton.extended(
                  onPressed: () {
                    showPosWarehousePicker(
                      context,
                      warehouses: _warehouses,
                      selected: _warehouses.first,
                    );
                  },
                  label: const Text('افتح الاختيار'),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('افتح الاختيار'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_warehouse_picker_390x844.png'),
    );
  });

  // نفس الحالة على فرع بمخزن واحد: الشريط مش بيظهر خالص.
  testWidgets('single warehouse hides the bar', (WidgetTester tester) async {
    await _pump(
      tester,
      size,
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_FakeCompanyContext.new),
          currentMemberProvider.overrideWith(_FakeCurrentMember.new),
          appConfigProvider.overrideWith(_FakeAppConfig.new),
          authProvider.overrideWith(_FakeAuth.new),
          activeShiftProvider.overrideWith(_FakeActiveShift.new),
          isOnlineProvider.overrideWith((Ref ref) => true),
          posWarehouseProvider.overrideWith(_SingleWarehouseController.new),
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
            appBar: AppBar(title: const Text('نقطة البيع')),
            body: const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _StaticCustomerBar(),
                PosWarehouseChip(),
                _StaticSearchField(),
                Expanded(child: _StaticCart()),
              ],
            ),
          ),
        ),
      ),
    );

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_warehouse_single_390x844.png'),
    );
  });
}

class _SingleWarehouseController extends PosWarehouseController {
  @override
  Future<PosWarehouseState> build(PosWarehouseScope arg) async {
    return const PosWarehouseState(
      warehouses: <WarehouseOption>[
        WarehouseOption(
          id: 'wh-main',
          name: 'المخزن الرئيسي',
          kind: 'main',
          branchId: 'branch-1',
          isDefault: true,
        ),
      ],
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
