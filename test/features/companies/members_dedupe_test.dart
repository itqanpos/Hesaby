// صفحة «الأعضاء» بتدمج ٣ مصادر. الشخص اللي ليه عضوية وموظف ومندوب كان
// بيظهر ٣ صفوف والعدّاد بيعدّه ٣ — الاختبار ده بيثبت إنه بيظهر مرة واحدة.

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

CompanyMember _member(String id, String userId, String name) => CompanyMember(
      id: id,
      companyId: 'co-1',
      userId: userId,
      role: 'cashier',
      isActive: true,
      deniedPermissions: const <String>[],
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      displayName: name,
    );

Employee _employee(String id, String name, {String? memberId}) => Employee(
      id: id,
      companyId: 'co-1',
      fullName: name,
      baseSalary: 0,
      isActive: true,
      companyMemberId: memberId,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

SalesRep _rep(String id, String userId, String name) => SalesRep(
      id: id,
      companyId: 'co-1',
      userId: userId,
      fullName: name,
      repType: 'custody',
      branchId: 'b1',
      branchName: 'الرئيسي',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeMembers extends MembersNotifier {
  @override
  Future<List<CompanyMember>> build() async => <CompanyMember>[
        _member('m1', 'u1', 'طارق'),
        _member('m2', 'u2', 'محمد'),
      ];
}

class _FakeEmployees extends EmployeesNotifier {
  @override
  Future<List<Employee>> build() async => <Employee>[
        // نفس شخص العضو m1، ونفس شخص العضو m2.
        _employee('e1', 'طارق', memberId: 'm1'),
        _employee('e2', 'محمد', memberId: 'm2'),
        // موظف مش مرتبط بعضو: لازم يظهر.
        _employee('e3', 'سامي'),
      ];
}

class _FakeReps extends SalesRepsNotifier {
  @override
  Future<List<SalesRep>> build() async => <SalesRep>[
        // مندوب مربوط بعضو (نفس u1).
        _rep('r1', 'u1', 'طارق'),
      ];
}

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        membersProvider.overrideWith(_FakeMembers.new),
        employeesProvider.overrideWith(_FakeEmployees.new),
        salesRepsProvider.overrideWith(_FakeReps.new),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: MembersPage(embedded: true, onAddMember: () {}, onAddRep: () {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // الموبايل هو المسار اللي بيعرض اللستة المدمجة. الديسكتوب جدوله بياخد
  // الأعضاء بس — ده مذكور في التقرير كمشكلة منفصلة.
  for (final (String label, Size size) in <(String, Size)>[
    ('390', const Size(390, 844)),
  ]) {
    testWidgets('شخص واحد في التلات جداول = صف واحد $label', (
      WidgetTester tester,
    ) async {
      await _pump(tester, size);

      // ملاحظة: على الديسكتوب الجدول بيتبني من الأعضاء بس (مش من اللستة
      // طارق: عضو + موظف + مندوب → صف واحد.
      expect(find.text('طارق'), findsOneWidget);
      // محمد: عضو + موظف → صف واحد.
      expect(find.text('محمد'), findsOneWidget);
      // سامي: موظف مش مرتبط بعضو → بيظهر عادي.
      expect(find.text('سامي'), findsOneWidget);

      // العدّاد بيعدّ الصفوف اللي المستخدم شايفها بعد إزالة التكرار:
      // طارق + محمد + سامي = 3 إجمالي، 3 نشط، 0 معطّل.
      // (قبل كده كان بيعدّ الأعضاء بس — 2 — وسامي كان ظاهر ومش محسوب.)
      expect(find.text('3'), findsNWidgets(2));
      expect(find.text('0'), findsOneWidget);
    });

    testWidgets('فلتر «مندوب» بيعرض المناديب من sales_reps $label', (
      WidgetTester tester,
    ) async {
      await _pump(tester, size);

      await tester.tap(find.text('مندوب').first);
      await tester.pumpAndSettle();

      // طارق مندوب وعنده عضوية في نفس الوقت — لازم يظهر في فلتر «مندوب».
      // قبل الإصلاح كان بيتشال في إزالة التكرار (عشان عضويته) فالقايمة تطلع فاضية.
      expect(find.text('طارق'), findsOneWidget);
      expect(find.text('محمد'), findsNothing);

      // العدادات بتتحسب على نفس الصفوف اللي المستخدم شايفها.
      expect(find.text('1'), findsNWidgets(2));
    });

    testWidgets('فلتر «موظف» بيستبعد المناديب $label', (
      WidgetTester tester,
    ) async {
      await _pump(tester, size);

      await tester.tap(find.text('موظف').first);
      await tester.pumpAndSettle();

      // طارق مندوب → مش موظف. محمد عضو عادي، وسامي موظف من غير عضوية.
      expect(find.text('طارق'), findsNothing);
      expect(find.text('محمد'), findsOneWidget);
      expect(find.text('سامي'), findsOneWidget);
      expect(find.text('2'), findsNWidgets(2));
    });
  }
}
