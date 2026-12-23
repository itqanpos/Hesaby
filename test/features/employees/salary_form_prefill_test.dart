// test/features/employees/salary_form_prefill_test.dart
//
// شاشة «تعديل راتب» لازم تفتح بأرقام، مش فاضية:
//   • الأساسي من ملف الموظف لو الكشف المحفوظ أساسيه صفر/فاضي.
//   • أيام الغياب/الإجازات من سجلات الحضور لو الحقل فاضي — سواء راتب جديد
//     أو مسودة محفوظة.
//   • القيمة المحفوظة على الكشف هي الأولوية، وما بتتغيّرش.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/employees/domain/entities/employee.dart';
import 'package:hesabi/features/employees/domain/entities/employee_advance.dart';
import 'package:hesabi/features/employees/domain/entities/employee_salary.dart';
import 'package:hesabi/features/employees/domain/payroll_calculator.dart';
import 'package:hesabi/features/employees/presentation/providers/payroll_providers.dart';
import 'package:hesabi/features/employees/presentation/widgets/salary_form_sheet.dart';

final DateTime _month = DateTime(2026, 12);

Employee _employee({double baseSalary = 0}) => Employee(
      id: 'e1',
      companyId: 'co-1',
      fullName: 'علي',
      baseSalary: baseSalary,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

EmployeeSalary _salary({
  double baseAmount = 0,
  double absenceDays = 0,
  double paidLeaveDays = 0,
  double unpaidLeaveDays = 0,
}) =>
    EmployeeSalary(
      id: 's1',
      companyId: 'co-1',
      employeeId: 'e1',
      salaryMonth: _month,
      baseAmount: baseAmount,
      bonuses: 2000,
      deductions: 0,
      advancesDeducted: 200,
      netAmount: 1800,
      paymentMethod: 'cash',
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
      absenceDays: absenceDays,
      paidLeaveDays: paidLeaveDays,
      unpaidLeaveDays: unpaidLeaveDays,
    );

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => const CompanyContextState();
}

class _FakeAdvances extends AdvancesNotifier {
  @override
  Future<List<EmployeeAdvance>> build() async => const <EmployeeAdvance>[];
}

Future<void> _open(
  WidgetTester tester, {
  required Employee employee,
  required PayrollInputs inputs,
  EmployeeSalary? existing,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        companyContextProvider.overrideWith(_FakeCompanyContext.new),
        advancesProvider.overrideWith(_FakeAdvances.new),
        payrollInputsProvider.overrideWith(
          (Ref ref, ({String employeeId, DateTime month}) args) async => inputs,
        ),
      ],
      child: MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showSalaryFormSheet(
                    context: context,
                    employee: employee,
                    salaryMonth: _month,
                    existing: existing,
                  ),
                  child: const Text('فتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('فتح'));
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, String label) {
  final TextField field = tester
      .widgetList<TextField>(find.byType(TextField))
      .firstWhere((TextField f) => f.decoration?.labelText == label);
  return field.controller?.text ?? '';
}

void main() {
  testWidgets('مسودة أساسيها صفر بتاخد أساسي الموظف من ملفه', (
    WidgetTester tester,
  ) async {
    await _open(
      tester,
      employee: _employee(),
      existing: _salary(),
      inputs: const PayrollInputs(
        baseSalary: 3000,
        daysInMonth: 31,
        absenceDays: 2,
        paidLeaveDays: 1,
      ),
    );

    expect(_fieldText(tester, 'الراتب الأساسي'), '3000');
    // الحوافز/الخصومات/السلف المحفوظة زي ما هي.
    expect(_fieldText(tester, 'الحوافز (+)'), '2000');
    expect(_fieldText(tester, 'خصم السلف (−)'), '200');
  });

  testWidgets('مسودة محفوظة فاضية أيامها بتتعبى من سجلات الحضور', (
    WidgetTester tester,
  ) async {
    await _open(
      tester,
      employee: _employee(baseSalary: 3000),
      existing: _salary(baseAmount: 3000),
      inputs: const PayrollInputs(
        baseSalary: 3000,
        daysInMonth: 31,
        absenceDays: 2,
        paidLeaveDays: 1,
        unpaidLeaveDays: 3,
      ),
    );

    expect(_fieldText(tester, 'أيام الغياب (−)'), '2');
    expect(_fieldText(tester, 'أيام إجازة مدفوعة'), '1');
    expect(_fieldText(tester, 'أيام إجازة غير مدفوعة (−)'), '3');
  });

  testWidgets('الأرقام المحفوظة على الكشف مش بتتغيّر بالحضور', (
    WidgetTester tester,
  ) async {
    await _open(
      tester,
      employee: _employee(baseSalary: 3000),
      existing: _salary(
        baseAmount: 3000,
        absenceDays: 5,
        paidLeaveDays: 2,
        unpaidLeaveDays: 4,
      ),
      inputs: const PayrollInputs(
        baseSalary: 3000,
        daysInMonth: 31,
        absenceDays: 1,
        paidLeaveDays: 1,
        unpaidLeaveDays: 1,
      ),
    );

    expect(_fieldText(tester, 'أيام الغياب (−)'), '5');
    expect(_fieldText(tester, 'أيام إجازة مدفوعة'), '2');
    expect(_fieldText(tester, 'أيام إجازة غير مدفوعة (−)'), '4');
  });

  testWidgets('راتب جديد بيتعبى أساسيه وأيامه من الملف والحضور', (
    WidgetTester tester,
  ) async {
    await _open(
      tester,
      employee: _employee(),
      inputs: const PayrollInputs(
        baseSalary: 3000,
        daysInMonth: 31,
        absenceDays: 1,
      ),
    );

    expect(_fieldText(tester, 'الراتب الأساسي'), '3000');
    expect(_fieldText(tester, 'أيام الغياب (−)'), '1');
    expect(_fieldText(tester, 'أيام إجازة مدفوعة'), '');
  });
}
