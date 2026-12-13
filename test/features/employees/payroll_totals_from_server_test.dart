// test/features/employees/payroll_totals_from_server_test.dart
//
// إجماليات السلف والرواتب بتيجي من السيرفر.
//
// الشاشتين كانوا بيجمعوا الصفوف المحمّلة: السلف حدها 200 والرواتب 500، فالكارت
// اللي فوق بيبقى ناقص من غير ما حد ياخد باله. الاختبارات دي بتدي المستودع صفوف
// مجموعها مختلف عن الإجمالي الحقيقي، وبتتأكد إن المعروض هو رقم السيرفر.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/employees/domain/entities/employee.dart';
import 'package:hesabi/features/employees/domain/entities/employee_advance.dart';
import 'package:hesabi/features/employees/domain/entities/employee_salary.dart';
import 'package:hesabi/features/employees/domain/entities/payroll_totals.dart';
import 'package:hesabi/features/employees/domain/repositories/employee_advance_repository.dart';
import 'package:hesabi/features/employees/domain/repositories/employee_repository.dart';
import 'package:hesabi/features/employees/domain/repositories/employee_salary_repository.dart';
import 'package:hesabi/features/employees/presentation/providers/employee_providers.dart';
import 'package:hesabi/features/employees/presentation/providers/payroll_providers.dart';

final DateTime _advanceDate = DateTime(2026, 11, 2, 10);
final DateTime _createdAt = DateTime(2026, 11, 2, 10);

EmployeeAdvance _advance({required String id, required double amount}) {
  return EmployeeAdvance(
    id: id,
    companyId: 'company-1',
    employeeId: 'emp-1',
    employeeName: 'موظف',
    amount: amount,
    remainingAmount: amount,
    advanceDate: _advanceDate,
    status: AdvanceStatus.open,
    createdAt: _createdAt,
    updatedAt: _createdAt,
  );
}

EmployeeSalary _salary({required String id, required double net, bool paid = false}) {
  return EmployeeSalary(
    id: id,
    companyId: 'company-1',
    employeeId: 'emp-1',
    employeeName: 'موظف',
    salaryMonth: DateTime(2026, 10, 1),
    baseAmount: net,
    bonuses: 0,
    deductions: 0,
    advancesDeducted: 0,
    netAmount: net,
    paymentMethod: 'cash',
    paidAt: paid ? DateTime(2026, 10, 28) : null,
    notes: null,
    createdAt: _createdAt,
    updatedAt: _createdAt,
  );
}

class _FakeAdvanceRepository implements EmployeeAdvanceRepository {
  int totalsCalls = 0;

  @override
  Future<List<EmployeeAdvance>> listAdvances({
    required String companyId,
    String? employeeId,
    bool onlyOpen = false,
    int limit = 200,
  }) async =>
      <EmployeeAdvance>[_advance(id: 'a1', amount: 100)];

  @override
  Future<AdvancesTotals> advancesTotals({required String companyId}) async {
    totalsCalls++;
    return const AdvancesTotals(
      advancesCount: 250,
      openCount: 180,
      openRemaining: 9000,
      totalPaid: 20000,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSalaryRepository implements EmployeeSalaryRepository {
  int totalsCalls = 0;
  DateTime? lastMonth;

  @override
  Future<List<EmployeeSalary>> listSalaries({
    required String companyId,
    DateTime? monthStart,
    String? employeeId,
    int limit = 500,
  }) async =>
      <EmployeeSalary>[_salary(id: 's1', net: 700)];

  @override
  Future<PayrollTotals> payrollTotals({
    required String companyId,
    required DateTime month,
  }) async {
    totalsCalls++;
    lastMonth = month;
    return const PayrollTotals(
      salariesCount: 2,
      netTotal: 14000,
      paidTotal: 4500,
      unpaidTotal: 9500,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeEmployeeRepository implements EmployeeRepository {
  @override
  Future<List<Employee>> listEmployees(
    String companyId, {
    bool includeInactive = false,
  }) async =>
      const <Employee>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'company-1',
          name: 'شركة اختبار',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

ProviderContainer _container({
  _FakeAdvanceRepository? advances,
  _FakeSalaryRepository? salaries,
}) {
  final ProviderContainer c = ProviderContainer(
    overrides: <Override>[
      companyContextProvider.overrideWith(_CompanyContext.new),
      if (advances != null)
        advanceRepositoryProvider.overrideWithValue(advances),
      if (salaries != null) salaryRepositoryProvider.overrideWithValue(salaries),
      employeeRepositoryProvider.overrideWithValue(_FakeEmployeeRepository()),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('advances totals come from the server, not from the loaded page', () async {
    final _FakeAdvanceRepository repo = _FakeAdvanceRepository();
    final ProviderContainer c = _container(advances: repo);

    final AdvancesTotals totals = await c.read(advancesTotalsProvider.future);

    expect(repo.totalsCalls, 1);
    expect(totals.advancesCount, 250, reason: 'عدد السلف كلها');
    expect(totals.openCount, 180);
    expect(totals.openRemaining, 9000);
    expect(totals.totalPaid, 20000);

    // الصفحة بتحمّل سلفة واحدة بـ100 جنيه — لو الكارت اتغذّى منها كان هيعرض 1.
    final List<EmployeeAdvance> page =
        await c.read(advancesProvider.future);
    expect(page.length, 1);
    expect(page.first.amount, 100);
  });

  test('payroll totals are asked for the selected month', () async {
    final _FakeSalaryRepository repo = _FakeSalaryRepository();
    final ProviderContainer c = _container(salaries: repo);

    c.read(salaryMonthProvider.notifier).setMonth(DateTime(2026, 10, 1));
    final PayrollTotals totals = await c.read(payrollTotalsProvider.future);

    expect(repo.totalsCalls, 1);
    expect(repo.lastMonth, DateTime(2026, 10, 1));
    expect(totals.salariesCount, 2);
    expect(totals.netTotal, 14000);
    expect(totals.paidTotal, 4500);
    expect(totals.unpaidTotal, 9500);
    expect(totals.netTotal, totals.paidTotal + totals.unpaidTotal);
  });
}
