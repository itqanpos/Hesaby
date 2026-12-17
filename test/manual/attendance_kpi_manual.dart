// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/attendance_kpi_manual.dart
//
// شريط مؤشرات «سجل الحضور» على ٣٩٠: ٤ موظفين — واحد حاضر، واحد متأخر،
// واحد إجازة، وواحد من غير سجل خالص. البيانات مصطنعة.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/app_config/admin_app_config.dart';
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
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/features/employees/domain/entities/attendance_record.dart';
import 'package:hesabi/features/employees/domain/entities/employee.dart';
import 'package:hesabi/features/employees/presentation/pages/attendance_page.dart';
import 'package:hesabi/features/employees/presentation/providers/attendance_providers.dart';
import 'package:hesabi/features/employees/presentation/providers/employee_providers.dart';
import 'package:hesabi/features/notifications/presentation/providers/notifications_live_provider.dart';
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/l10n/app_localizations.dart';

const String _companyId = 'company-1';
final DateTime _day = DateTime(2026, 12, 17);

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(name);
    cairo.addFont(Future<ByteData>.value(data));
  }
  await cairo.load();

  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File icons = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      Future<ByteData>.value(ByteData.view(icons.readAsBytesSync().buffer)),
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

Employee _emp(String id, String name) => Employee(
      id: id,
      companyId: _companyId,
      fullName: name,
      baseSalary: 5000,
      isActive: true,
      createdAt: _day,
      updatedAt: _day,
    );

AttendanceRecord _rec(String id, String employeeId, String name,
        AttendanceStatus status) =>
    AttendanceRecord(
      id: id,
      companyId: _companyId,
      employeeId: employeeId,
      date: _day,
      status: status,
      employeeName: name,
      createdAt: _day,
      updatedAt: _day,
    );

class _FakeAttendance extends AttendanceNotifier {
  @override
  Future<List<AttendanceRecord>> build() async => <AttendanceRecord>[
        _rec('r1', 'e1', 'أحمد مصطفي', AttendanceStatus.present),
        _rec('r2', 'e2', 'خالد إبراهيم', AttendanceStatus.late),
        _rec('r3', 'e3', 'محمود سيد', AttendanceStatus.leave),
        // e4 مالوش سجل خالص
      ];
}

class _FakeEmployees extends EmployeesNotifier {
  @override
  Future<List<Employee>> build() async => <Employee>[
        _emp('e1', 'أحمد مصطفي'),
        _emp('e2', 'خالد إبراهيم'),
        _emp('e3', 'محمود سيد'),
        _emp('e4', 'سيد فتحي'),
      ];
}

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[
          Company(
            id: _companyId,
            name: 'شركة اختبار',
            currency: 'EGP',
            timezone: 'Africa/Cairo',
            isActive: true,
            createdAt: _day,
            updatedAt: _day,
          ),
        ],
        currentCompany: Company(
          id: _companyId,
          name: 'شركة اختبار',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          createdAt: _day,
          updatedAt: _day,
        ),
        branches: <Branch>[
          Branch(
            id: 'b1',
            companyId: _companyId,
            name: 'الرئيسي',
            isActive: true,
            createdAt: _day,
            updatedAt: _day,
          ),
        ],
        currentBranch: Branch(
          id: 'b1',
          companyId: _companyId,
          name: 'الرئيسي',
          isActive: true,
          createdAt: _day,
          updatedAt: _day,
        ),
      );
}

class _FakeCurrentMember extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => CompanyMember(
        id: 'm1',
        companyId: _companyId,
        userId: 'u1',
        role: 'owner',
        isActive: true,
        deniedPermissions: const <String>[],
        createdAt: _day,
        updatedAt: _day,
        displayName: 'أحمد',
        email: 'a@example.com',
      );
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
  Future<Shift?> build() async => null;
}

void main() {
  testWidgets('attendance KPI — 390', (WidgetTester tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          attendanceProvider.overrideWith(_FakeAttendance.new),
          employeesProvider.overrideWith(_FakeEmployees.new),
          companyContextProvider.overrideWith(_FakeCompanyContext.new),
          currentMemberProvider.overrideWith(_FakeCurrentMember.new),
          appConfigProvider.overrideWith(_FakeAppConfig.new),
          authProvider.overrideWith(_FakeAuth.new),
          activeShiftProvider.overrideWith(_FakeActiveShift.new),
          pendingStockRequestsCountProvider.overrideWith((Ref ref) => 0),
          isOnlineProvider.overrideWith((Ref ref) => true),
          notificationsLiveProvider.overrideWithValue(null),
          customersLiveProvider.overrideWithValue(null),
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
          home: const AttendancePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/attendance-kpi-390.png'),
    );
  });
}
