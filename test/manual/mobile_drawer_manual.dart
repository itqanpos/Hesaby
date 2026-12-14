// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/mobile_drawer_manual.dart
//
// بيرندر السايد بار (drawer) على الموبايل مقفول ومفتوح على 390×844 و360×800.
// ده رندر من الـwidget الحقيقي جوه هارنس، مش سكرين شوت من التطبيق.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/app_config/admin_app_config.dart';
import 'package:hesabi/core/app_config/app_config_provider.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/l10n/app_localizations.dart';
import 'package:hesabi/shared/layouts/app_navigation.dart';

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

  final File icons = File(
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
    await materialIcons.load();
  }
}

ThemeData _cairoTheme() {
  final ThemeData base = AppTheme.light();
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Cairo'),
  );
}

final DateTime _now = DateTime(2026, 12, 14);

final Company _company = Company(
  id: 'company-1',
  name: 'شركة اختبار',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final Branch _branch = Branch(
  id: 'branch-1',
  companyId: 'company-1',
  name: 'الرئيسي',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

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
  Future<CompanyMember?> build() async => null;
}

class _FakeAppConfig extends AppConfigNotifier {
  @override
  Future<AdminAppConfig> build() async => AdminAppConfig.defaults();
}

final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

Widget _app() {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      currentMemberProvider.overrideWith(_FakeCurrentMember.new),
      appConfigProvider.overrideWith(_FakeAppConfig.new),
      pendingStockRequestsCountProvider.overrideWith((Ref ref) => 0),
      isOnlineProvider.overrideWith((Ref ref) => true),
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
        key: _scaffoldKey,
        appBar: AppBar(title: const Text('الرئيسية')),
        drawer: const AppDrawer(),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: <Widget>[
            for (int i = 0; i < 6; i++)
              Container(
                height: 76,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8E7)),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  const List<Size> sizes = <Size>[Size(390, 844), Size(360, 800)];

  for (final Size size in sizes) {
    final String tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('drawer closed $tag', (WidgetTester tester) async {
      await _pump(tester, size);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/mobile_drawer_closed_$tag.png'),
      );
    });

    testWidgets('drawer open $tag', (WidgetTester tester) async {
      await _pump(tester, size);
      _scaffoldKey.currentState!.openDrawer();
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/mobile_drawer_open_$tag.png'),
      );
    });
  }
}
