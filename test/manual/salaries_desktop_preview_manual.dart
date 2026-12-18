// رندر شاشة «الرواتب» على الويندوز — للفحص البصري فقط.
//
// الأرقام هنا محسوبة من نفس مدخلات كل موظف (أساسي + حوافز − خصومات − سلف)،
// والإجماليات = مجموع الصفوف، عشان الصورة تبقى متسقة مع نفسها.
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
import 'package:hesabi/features/employees/domain/entities/employee.dart';
import 'package:hesabi/features/employees/domain/entities/employee_salary.dart';
import 'package:hesabi/features/employees/domain/entities/payroll_totals.dart';
import 'package:hesabi/features/employees/presentation/pages/salaries_page.dart';
import 'package:hesabi/features/employees/presentation/providers/employee_providers.dart';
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

Employee _emp(String id, String name, double base) => Employee(
      id: id,
      companyId: 'co1',
      fullName: name,
      baseSalary: base,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeEmployees extends EmployeesNotifier {
  @override
  Future<List<Employee>> build() async => <Employee>[
        _emp('e1', 'محمد عبد الله', 6000),
        _emp('e2', 'أحمد سمير', 4500),
        _emp('e3', 'سيد إبراهيم', 8000),
      ];
}

EmployeeSalary _sal(
  String id,
  String employeeId,
  String name, {
  required double base,
  required double bonuses,
  required double deductions,
  required double advances,
  DateTime? paidAt,
}) {
  // نفس معادلة الصافي اللي الشاشة بتعرضها: أساسي + حوافز − خصومات − سلف.
  final double net = base + bonuses - deductions - advances;
  return EmployeeSalary(
    id: id,
    companyId: 'co1',
    employeeId: employeeId,
    employeeName: name,
    salaryMonth: DateTime(2026, 12, 1),
    baseAmount: base,
    bonuses: bonuses,
    deductions: deductions,
    advancesDeducted: advances,
    netAmount: net,
    paymentMethod: 'cash',
    paidAt: paidAt,
    createdAt: DateTime(2026, 12, 1),
    updatedAt: DateTime(2026, 12, 1),
  );
}

class _FakeSalaries extends SalariesNotifier {
  @override
  Future<List<EmployeeSalary>> build() async => <EmployeeSalary>[
        _sal(
          's1',
          'e1',
          'محمد عبد الله',
          base: 6000,
          bonuses: 500,
          deductions: 100,
          advances: 200,
          paidAt: DateTime(2026, 12, 3),
        ),
        _sal(
          's2',
          'e2',
          'أحمد سمير',
          base: 4500,
          bonuses: 0,
          deductions: 0,
          advances: 500,
        ),
        _sal(
          's3',
          'e3',
          'سيد إبراهيم',
          base: 8000,
          bonuses: 1000,
          deductions: 250,
          advances: 0,
        ),
      ];
}

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview salaries desktop', (tester) async {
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
          employeesProvider.overrideWith(_FakeEmployees.new),
          salariesProvider.overrideWith(_FakeSalaries.new),
          salaryMonthProvider.overrideWith(_FixedSalaryMonth.new),
          payrollTotalsProvider.overrideWith(
            (Ref ref) async => const PayrollTotals(
              salariesCount: 3,
              netTotal: 18950,
              paidTotal: 6200,
              unpaidTotal: 12750,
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
          home: const SalariesPage(),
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
      await File('/downloads/salaries-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
}

/// شهر ثابت (ديسمبر 2026) عشان العنوان في الصورة ما يتغيرش مع تاريخ التشغيل.
class _FixedSalaryMonth extends SalaryMonthNotifier {
  @override
  DateTime build() => DateTime(2026, 12, 1);
}
