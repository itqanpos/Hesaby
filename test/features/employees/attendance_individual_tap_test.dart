// test/features/employees/attendance_individual_tap_test.dart
//
// دوسة الحضور الفردية لازم تتنفذ فعلاً وتقول للمستخدم حصل إيه.
//
// قبل كده كانت `ref.read(...).upsert(...)` من غير await ولا try/catch، فأي
// خطأ كان بيتبلع في صمت — لا توست ولا تغيير.

import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/employees/domain/entities/attendance_record.dart';
import 'package:hesabi/features/employees/domain/entities/employee.dart';
import 'package:hesabi/features/employees/presentation/pages/attendance_page.dart';
import 'package:hesabi/features/employees/presentation/providers/attendance_providers.dart';
import 'package:hesabi/features/employees/presentation/providers/employee_providers.dart';

Employee _employee() => Employee(
      id: 'e1',
      companyId: 'co-1',
      fullName: 'موظف أول',
      baseSalary: 1000,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeEmployees extends EmployeesNotifier {
  @override
  Future<List<Employee>> build() async => <Employee>[_employee()];
}

class _RecordingAttendance extends AttendanceNotifier {
  int upserts = 0;
  AttendanceStatus? lastStatus;
  DateTime? lastCheckIn;

  @override
  Future<List<AttendanceRecord>> build() async => const <AttendanceRecord>[];

  @override
  Future<AttendanceRecord> upsert({
    required String employeeId,
    required AttendanceStatus status,
    DateTime? checkInTime,
    DateTime? checkOutTime,
    String? notes,
    double overtimeHours = 0,
  }) async {
    upserts++;
    lastStatus = status;
    lastCheckIn = checkInTime;
    return AttendanceRecord(
      id: 'a1',
      companyId: 'co-1',
      employeeId: employeeId,
      date: DateTime(2026, 12, 20),
      status: status,
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 20),
    );
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en_US');
  });

  testWidgets('الدوسة على الكارت بتفتح شيت التسجيل وتحفظ الحالة', (
    WidgetTester tester,
  ) async {
    final _RecordingAttendance fake = _RecordingAttendance();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          employeesProvider.overrideWith(_FakeEmployees.new),
          attendanceProvider.overrideWith(() => fake),
        ],
        child: const MaterialApp(home: Scaffold(body: AttendancePage())),
      ),
    );
    await tester.pumpAndSettle();

    // الشكل المضغوط: الكارت نفسه هو اللي بيتداس، مش زرار حالة.
    await tester.tap(find.textContaining('موظف أول').first);
    await tester.pumpAndSettle();

    // الشيت فيه الحالات + الأوقات + حفظ.
    expect(find.text('حفظ'), findsOneWidget);
    await tester.tap(find.text('حاضر').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(fake.upserts, 1);
    expect(fake.lastStatus, AttendanceStatus.present);
    expect(fake.lastCheckIn, isNotNull);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });
}
