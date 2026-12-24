// test/features/employees/attendance_bulk_present_test.dart
//
// «تحضير الباقي» لازم يحضّر اللي لسه مالوش سجل بس، والعدد اللي على الزرار
// لازم يساوي عدد الصفوف اللي هيتغيّر فعلًا — مش كل الموظفين.

import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/employees/domain/entities/attendance_record.dart';
import 'package:hesabi/features/employees/domain/entities/employee.dart';
import 'package:hesabi/features/employees/presentation/pages/attendance_page.dart';
import 'package:hesabi/features/employees/presentation/providers/attendance_providers.dart';
import 'package:hesabi/features/employees/presentation/providers/employee_providers.dart';

Employee _employee(String id, String name) => Employee(
      id: id,
      companyId: 'co-1',
      fullName: name,
      baseSalary: 1000,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeEmployees extends EmployeesNotifier {
  @override
  Future<List<Employee>> build() async => <Employee>[
        _employee('e1', 'مسجل بالفعل'),
        _employee('e2', 'لسه مالوش سجل'),
      ];
}

class _RecordingAttendance extends AttendanceNotifier {
  final List<String> upsertedIds = <String>[];

  @override
  Future<List<AttendanceRecord>> build() async => <AttendanceRecord>[
        AttendanceRecord(
          id: 'a1',
          companyId: 'co-1',
          employeeId: 'e1',
          date: DateTime.now(),
          status: AttendanceStatus.present,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      ];

  @override
  Future<AttendanceRecord> upsert({
    required String employeeId,
    required AttendanceStatus status,
    DateTime? checkInTime,
    DateTime? checkOutTime,
    String? notes,
    double overtimeHours = 0,
  }) async {
    upsertedIds.add(employeeId);
    return AttendanceRecord(
      id: 'a-${upsertedIds.length}',
      companyId: 'co-1',
      employeeId: employeeId,
      date: DateTime.now(),
      status: status,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en_US');
  });

  testWidgets('الزرار بيعدّ اللي لسه مالوش سجل بس', (WidgetTester tester) async {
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

    // موظف واحد بس مالوش سجل، فالنص لازم يقول (1) مش (2).
    expect(find.text('تحضير الباقي (1)'), findsOneWidget);

    await tester.tap(find.text('تحضير الباقي (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();

    // اللي متسجل مايتلمسش.
    expect(fake.upsertedIds, <String>['e2']);
    await tester.pump(const Duration(seconds: 4));
  });
}
