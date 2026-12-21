// test/goldens/members_kpi_golden_test.dart
//
// عدّاد صفحة الفريق لازم يعدّ الصفوف اللي المستخدم شايفها.
//
// الباج اللي اتصلح: «الإجمالي» كان بيعدّ الأعضاء بس، فالموظف اللي ماعندوش
// عضوية («لا يوجد حساب دخول») كان ظاهر في القايمة ومش محسوب — 4 صفوف
// و«الإجمالي 3».
//
// البيانات مزيّفة — الغرض تثبيت القاعدة مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/pages/members_page.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/features/employees/domain/entities/employee.dart';
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/presentation/providers/employee_providers.dart';
import 'package:hesabi/features/employees/presentation/providers/sales_rep_providers.dart';

import 'golden_harness.dart';

CompanyMember _member(String id, String name) => CompanyMember(
      id: id,
      companyId: 'co-1',
      userId: 'u-$id',
      role: 'member',
      isActive: true,
      deniedPermissions: const <String>[],
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      displayName: name,
      email: '$id@hesaby.test',
    );

Employee _employeeNoAccount(String id, String name) => Employee(
      id: id,
      companyId: 'co-1',
      fullName: name,
      baseSalary: 1000,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeMembers extends MembersNotifier {
  _FakeMembers(this._rows);
  final List<CompanyMember> _rows;
  @override
  Future<List<CompanyMember>> build() async => _rows;
}

class _FakeEmployees extends EmployeesNotifier {
  _FakeEmployees(this._rows);
  final List<Employee> _rows;
  @override
  Future<List<Employee>> build() async => _rows;
}

class _FakeReps extends SalesRepsNotifier {
  _FakeReps(this._rows);
  final List<SalesRep> _rows;
  @override
  Future<List<SalesRep>> build() async => _rows;
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('الفريق — الإجمالي يعدّ الصفوف مش الحسابات', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const MembersPage(),
      overrides: <Override>[
        membersProvider.overrideWith(
          () => _FakeMembers(<CompanyMember>[
            _member('m1', 'عضو أول'),
            _member('m2', 'عضو تاني'),
            _member('m3', 'عضو تالت'),
          ]),
        ),
        employeesProvider.overrideWith(
          () => _FakeEmployees(<Employee>[
            _employeeNoAccount('e1', 'موظف بدون حساب دخول'),
          ]),
        ),
        salesRepsProvider.overrideWith(() => _FakeReps(const <SalesRep>[])),
      ],
    );

    // 3 أعضاء + موظف واحد = 4 صفوف، والإجمالي لازم يقول 4.
    expect(find.text('موظف بدون حساب دخول'), findsOneWidget);
    // «4» ممكن تظهر في مكان تاني في الشاشة، فالتأكيد على وجودها + الصورة
    // بتثبّت إن الرقم اللي في كارت «الإجمالي» هو 4.
    expect(find.text('4'), findsWidgets);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/members_kpi_390.png'),
    );
  });

  testWidgets('الفريق — الديسكتوب: الموظف بدون حساب دخول ظاهر في الجدول', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const MembersPage(),
      size: const Size(1280, 800),
      overrides: <Override>[
        membersProvider.overrideWith(
          () => _FakeMembers(<CompanyMember>[
            _member('m1', 'عضو أول'),
            _member('m2', 'عضو تاني'),
          ]),
        ),
        employeesProvider.overrideWith(
          () => _FakeEmployees(<Employee>[
            _employeeNoAccount('e1', 'موظف بدون حساب دخول'),
          ]),
        ),
        salesRepsProvider.overrideWith(() => _FakeReps(const <SalesRep>[])),
      ],
    );

    // الجدول على الديسكتوب لازم يعرض نفس صفوف العداد والقايمة.
    expect(find.text('موظف بدون حساب دخول'), findsOneWidget);
    expect(find.text('عضو أول'), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/members_table_desktop_1280.png'),
    );
  });
}
