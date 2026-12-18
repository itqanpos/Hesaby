// رندر شاشة «سلف الموظفين» على الويندوز — للفحص البصري فقط.
//
// الإجماليات محسوبة من نفس السلف المعروضة (مبلغ − متبقي = المخصوم)،
// عشان الصورة متسقة مع نفسها.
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
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/employees/domain/entities/employee_advance.dart';
import 'package:hesabi/features/employees/domain/entities/payroll_totals.dart';
import 'package:hesabi/features/employees/presentation/pages/advances_page.dart';
import 'package:hesabi/features/employees/presentation/providers/payroll_providers.dart';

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

EmployeeAdvance _adv(
  String id,
  String employeeId,
  String name, {
  required double amount,
  required double remaining,
  AdvanceStatus status = AdvanceStatus.open,
  String? reason,
}) =>
    EmployeeAdvance(
      id: id,
      companyId: 'co1',
      employeeId: employeeId,
      employeeName: name,
      amount: amount,
      remainingAmount: remaining,
      advanceDate: DateTime(2026, 12, 10),
      status: status,
      reason: reason,
      createdAt: DateTime(2026, 12, 10),
      updatedAt: DateTime(2026, 12, 10),
    );

class _FakeAdvances extends AdvancesNotifier {
  @override
  Future<List<EmployeeAdvance>> build() async => <EmployeeAdvance>[
        _adv('a1', 'e1', 'محمد عبد الله',
            amount: 1000, remaining: 600, reason: 'ظرف عائلي'),
        _adv('a2', 'e2', 'أحمد سمير',
            amount: 500, remaining: 0, status: AdvanceStatus.deducted),
        _adv('a3', 'e3', 'سيد إبراهيم',
            amount: 750, remaining: 750, reason: 'مصاريف نقل'),
      ];
}

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview advances desktop', (tester) async {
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
          advancesProvider.overrideWith(_FakeAdvances.new),
          // 3 سلف: مبلغ إجمالي 2,250 · متبقي 1,350 · مخصوم 900.
          advancesTotalsProvider.overrideWith(
            (Ref ref) async => const AdvancesTotals(
              advancesCount: 3,
              openCount: 2,
              openRemaining: 1350,
              totalPaid: 2250,
            ),
          ),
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
          home: const AdvancesPage(),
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
      await File('/downloads/advances-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
