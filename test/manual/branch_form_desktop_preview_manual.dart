// رندر شاشة «إضافة/تعديل فرع» على الويندوز — للفحص البصري فقط.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/pages/branch_form_page.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'co1',
          name: 'شركة اختبار — Instinct',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          subscriptionStatus: 'active',
          subscribedUntil: DateTime(2027, 6, 1),
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

const _teal = Color(0xff0f7b6c);

ThemeData _theme() => ThemeData(
      fontFamily: 'Cairo',
      colorScheme:
          ColorScheme.fromSeed(seedColor: _teal).copyWith(surface: Colors.white),
      scaffoldBackgroundColor: const Color(0xfff5f7f7),
    );

Future<void> _loadFonts(WidgetTester tester) async {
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
          ..addFont(File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
              .readAsBytes()
              .then(ByteData.sublistView)))
        .load();
  });
}

Widget _app(Widget home, {List<Override> overrides = const <Override>[]}) {
  return ProviderScope(
    overrides: <Override>[
      authProvider.overrideWith(_PreviewAuth.new),
      networkStatusStreamProvider
          .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      ...overrides,
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: home,
    ),
  );
}

Future<void> _shoot(WidgetTester tester, GlobalKey key, String path) async {
  await tester.runAsync(() async {
    final RenderRepaintBoundary boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage();
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    await File(path).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  testWidgets('preview branch form desktop — create', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _loadFonts(tester);

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: _app(const BranchFormPage()),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _shoot(tester, key, '/downloads/branch-form-desktop-real.png');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('preview branch form desktop — edit', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _loadFonts(tester);

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: _app(
        const BranchFormPage(branchId: 'b1'),
        overrides: <Override>[
          companyAllBranchesProvider.overrideWith((Ref ref) async => <Branch>[
                Branch(
                  id: 'b1',
                  companyId: 'co1',
                  name: 'فرع المنصورة',
                  code: 'MNS',
                  phone: '01019936233',
                  address: 'شارع الجيش، المنصورة، الدقهلية',
                  isActive: true,
                  createdAt: DateTime(2026, 1, 1),
                  updatedAt: DateTime(2026, 1, 1),
                ),
              ]),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _shoot(tester, key, '/downloads/branch-form-edit-desktop-real.png');
    debugDefaultTargetPlatformOverride = null;
  });
}
