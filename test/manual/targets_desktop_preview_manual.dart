// رندر شاشة «الأهداف والعمولات» على الويندوز — للفحص البصري فقط.
//
// الأرقام متسقة: صافي = إجمالي − مرتجعات، ونسبة الإنجاز = صافي ÷ الهدف.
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
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/features/targets/domain/entities/rep_target_info.dart';
import 'package:hesabi/features/targets/presentation/pages/targets_page.dart';
import 'package:hesabi/features/targets/presentation/providers/targets_providers.dart';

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

RepTargetInfo _info() => RepTargetInfo(
      target: 50000,
      commissionRate: 2.5,
      currentMonth: '2026-12',
      currentGrossSales: 36000,
      currentReturns: 1000,
      currentNetSales: 35000,
      currentInvoices: 42,
      daysInMonth: 31,
      daysElapsed: 17,
      monthlyHistory: const <RepMonthlyPerformance>[
        RepMonthlyPerformance(
          month: '2026-11',
          grossSales: 52000,
          returns: 2000,
          netSales: 50000,
          invoices: 48,
        ),
        RepMonthlyPerformance(
          month: '2026-10',
          grossSales: 38000,
          returns: 1500,
          netSales: 36500,
          invoices: 35,
        ),
      ],
    );

void main() {
  testWidgets('preview targets desktop', (tester) async {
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
            ..addFont(File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
    });
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: <Override>[
          authProvider.overrideWith(_PreviewAuth.new),
          networkStatusStreamProvider
              .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          companyContextProvider.overrideWith(_FakeCompanyContext.new),
          // مندوب بيفتح شاشته: مفيش قايمة اختيار مندوب.
          currentMemberProvider.overrideWith(_NoMember.new),
          myRepIdProvider.overrideWith((Ref ref) async => 'r1'),
          repTargetProvider.overrideWith((Ref ref, String repId) async => _info()),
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
          home: const TargetsPage(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/targets-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
}

class _NoMember extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => null;
}
