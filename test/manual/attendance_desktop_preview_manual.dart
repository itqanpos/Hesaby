// رندر شاشة «سجل الحضور» على الويندوز — للفحص البصري فقط.
//
// الحالات (حاضر/متأخر/إجازة/غائب) متسقة مع شرايط الأرقام فوق.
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
import 'package:hesabi/features/employees/domain/entities/attendance_record.dart';
import 'package:hesabi/features/employees/domain/entities/employee.dart';
import 'package:hesabi/features/employees/presentation/pages/attendance_page.dart';
import 'package:hesabi/features/employees/presentation/providers/attendance_providers.dart';
import 'package:hesabi/features/employees/presentation/providers/employee_providers.dart';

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

Employee _emp(String id, String name) => Employee(
      id: id,
      companyId: 'co1',
      fullName: name,
      baseSalary: 5000,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeEmployees extends EmployeesNotifier {
  @override
  Future<List<Employee>> build() async => <Employee>[
        _emp('e1', 'محمد عبد الله'),
        _emp('e2', 'أحمد سمير'),
        _emp('e3', 'سيد إبراهيم'),
        _emp('e4', 'هبة مصطفى'),
      ];
}

AttendanceRecord _rec(
  String id,
  String employeeId,
  String name,
  AttendanceStatus status,
) =>
    AttendanceRecord(
      id: id,
      companyId: 'co1',
      employeeId: employeeId,
      employeeName: name,
      date: DateTime(2026, 12, 17),
      status: status,
      checkInTime: status == AttendanceStatus.present ||
              status == AttendanceStatus.late
          ? DateTime(2026, 12, 17, 9, 5)
          : null,
      createdAt: DateTime(2026, 12, 17),
      updatedAt: DateTime(2026, 12, 17),
    );

class _FakeAttendance extends AttendanceNotifier {
  @override
  Future<List<AttendanceRecord>> build() async => <AttendanceRecord>[
        _rec('r1', 'e1', 'محمد عبد الله', AttendanceStatus.present),
        _rec('r2', 'e2', 'أحمد سمير', AttendanceStatus.late),
        _rec('r3', 'e3', 'سيد إبراهيم', AttendanceStatus.leave),
      ];
}

class _FixedAttendanceDate extends AttendanceDateNotifier {
  @override
  DateTime build() => DateTime(2026, 12, 17);
}

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview attendance desktop', (tester) async {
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
          attendanceProvider.overrideWith(_FakeAttendance.new),
          attendanceDateProvider.overrideWith(_FixedAttendanceDate.new),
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
          home: const AttendancePage(),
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
      await File('/downloads/attendance-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
